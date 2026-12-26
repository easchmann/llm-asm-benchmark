# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]        (dot product of row i with y_1)
#   x2[i] += sum_j A[j*n + i] * y_2[j]        (A trasposed times y_2)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no AVX-512), no external calls.

# Register map (System V arguments):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Callee-saved registers used:
#   rbx = A base pointer
#   r12 = outer loop counter (rows / columns remaining)
#   r13 = inner loop counter
#   r14 = n, kept CONSTANT (previous version wrongly reused the
#         decrementing outer counter as the inner count, so rows after
#         the first processed too few elements - that was the bug)
#   r15 = moving x2 pointer (part 2)
# Scratch:
#   r10 = moving A pointer, r11 = moving x1 pointer (part 1)
#   r15 = moving y1 pointer (part 1, reset from rcx each row)
#   r8  = moving y2 pointer (part 2)

    .text
    .globl mvt

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14          # r14 = n (constant, never modified)
    mov %r14, %r12          # r12 = row counter = n
    mov %r9,  %rbx          # rbx = A base
    mov %r9,  %r10          # r10 = moving A pointer (walks rows)
    mov %rsi, %r11          # r11 = moving x1 pointer

    # ---------------- Part 1: x1[i] += dot(row i of A, y_1) ----------------
.Lrow1:
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator a (low half lanes)
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator b (high half lanes)

    mov %r14, %r13          # inner counter = n (CONSTANT for every row)
    mov %rcx, %r15          # moving y_1 pointer, reset to base each row

.Lvec1:                             # process 8 columns per iteration
    cmp  $8, %r13
    jl   .Lrem1
    vmovupd   (%r10),     %ymm4
    vmovupd   (%r15),     %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0
    vmovupd   32(%r10),   %ymm4
    vmovupd   32(%r15),   %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1
    add $64, %r10
    add $64, %r15
    sub $8,  %r13
    jmp .Lvec1

.Lrem1:                             # scalar tail (n % 8 remaining columns)
    test %r13, %r13
    jz   .Lsum1
.Lsc1:
    vmovsd    (%r10),  %xmm4
    vmulsd    (%r15),  %xmm4, %xmm4
    vaddsd    %xmm4,   %xmm0, %xmm0
    add $8,  %r10
    add $8,  %r15
    dec %r13
    jnz .Lsc1

.Lsum1:                             # horizontal sum -> scalar
    vaddpd       %ymm1, %ymm0, %ymm0      # combine the two accumulators
    vextractf128 $1,    %ymm0, %xmm1      # high pair of lanes
    vaddpd       %xmm1, %xmm0, %xmm0      # (p0+p2, p1+p3)
    vhaddpd      %xmm0, %xmm0, %xmm0      # both lanes = total sum
    vaddsd       (%r11), %xmm0, %xmm0     # x1[i] += sum (keeps old value)
    vmovsd       %xmm0, (%r11)

    add $8, %r11            # advance x1
    # r10 already points at the start of the next row of A
    # (the inner loop consumed exactly n elements)
    dec %r12
    jnz .Lrow1

    # ---------------- Part 2: x2[i] += A[j*n + i] * y_2[j] ----------------
    # For each j, broadcast y_2[j] and add it times row j of A element-wise
    # into x2[0..n-1] (the transposed multiply, vectorized over i).
    mov %r14, %r12          # restore row counter = n
    mov %rbx, %r10          # r10 = moving A pointer (row j)
    # r8 already = y_2 (moving pointer), rdx = x2 base

.Lcol2:
    vbroadcastsd (%r8), %ymm6       # broadcast y_2[j] into all lanes

    mov %rdx, %r15          # moving x2 pointer, reset to base each row
    mov %r14, %r13          # inner counter = n (CONSTANT for every j)

.Lvec2:                             # process 8 indices per iteration
    cmp  $8, %r13
    jl   .Lrem2
    vmovupd   (%r15),     %ymm0
    vmovupd   (%r10),     %ymm1
    vmulpd    %ymm6, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    vmovupd   %ymm0, (%r15)
    vmovupd   32(%r15),   %ymm0
    vmovupd   32(%r10),   %ymm1
    vmulpd    %ymm6, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    vmovupd   %ymm0, 32(%r15)
    add $64, %r10
    add $64, %r15
    sub $8,  %r13
    jmp .Lvec2

.Lrem2:                             # scalar tail (n % 8 remaining indices)
    test %r13, %r13
    jz   .Lnext2
.Lsc2:
    vmovsd    (%r15), %xmm0
    vmovsd    (%r10), %xmm1
    vmulsd    %xmm6,  %xmm1, %xmm1
    vaddsd    %xmm1,  %xmm0, %xmm0
    vmovsd    %xmm0,  (%r15)
    add $8,  %r10
    add $8,  %r15
    dec %r13
    jnz .Lsc2

.Lnext2:
    add $8, %r8             # advance y_2 to next element
    # r10 already points at the start of the next row of A
    dec %r12
    jnz .Lcol2

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
