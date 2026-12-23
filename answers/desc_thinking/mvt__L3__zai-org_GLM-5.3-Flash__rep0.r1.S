# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]
#   x2[i] += sum_j A[j*n + i] * y_2[j]
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX (no AVX-512, no external calls).

    .text
    .globl mvt

mvt:
    # Register map (System V args):
    #   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    #
    # Callee-saved used:
    #   rbx = A base
    #   r12 = row/column counter
    #   r13 = inner element counter
    #   r14 = saved copy of n (part 2 needs the original value again)
    #   r15 = moving x2 pointer (part 2)
    # Scratch:
    #   rax = moving A row pointer, r10 = moving x1 (part 1)
    #   r11 = moving y1 (part 1), r8 = moving y2 (part 2)
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # r12 = n
    mov %rdi, %r14          # r14 = n (preserve for part 2)
    mov %r9,  %rbx          # rbx = A base

    # ---------------- Part 1: x1[i] += dot(row i of A, y1) ----------------
    mov %rsi, %r10          # r10 = moving x1 pointer
    mov %rcx, %r11          # r11 = moving y1 pointer
    mov %rbx, %rax          # rax = current row of A

.Lrow1:                     # loop over rows i (r12 times)
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator a
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator b

    mov %r12, %r13                  # r13 = n (column counter)

.Lvec1:                             # process 8 columns per iteration
    cmp  $8, %r13
    jl   .Lrem1
    vmovupd   (%rax),     %ymm4
    vmovupd   (%r11),     %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0
    vmovupd   32(%rax),   %ymm4
    vmovupd   32(%r11),   %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1
    add $64, %rax
    add $64, %r11
    sub $8,  %r13
    jmp .Lvec1

.Lrem1:                             # scalar tail (n % 8 columns)
    test %r13, %r13
    jz   .Lsum1
.Lsc1:
    vmovsd    (%rax),  %xmm4
    vmulsd    (%r11),  %xmm4, %xmm4
    vaddsd    %xmm4,   %xmm0, %xmm0
    add $8,  %rax
    add $8,  %r11
    dec %r13
    jnz .Lsc1

.Lsum1:                             # horizontal sum -> scalar
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1,    %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0    # both lanes = total sum
    vaddsd       (%r10), %xmm0, %xmm0   # x1[i] += sum
    vmovsd       %xmm0, (%r10)

    add $8, %r10            # advance x1
    mov %rcx, %r11          # reset y1 pointer for next row
    # rax already points to the start of the next row
    dec %r12
    jnz .Lrow1

    # ---------------- Part 2: x2[i] += A[j*n + i] * y2[j] ----------------
    # (transposed multiply, vectorized over i within each row j of A)
    mov %r14, %r12          # restore original n (r12 was consumed by part 1)
    mov %rbx, %rax          # rax = current row of A
    # r8 already = y2 (moving pointer), rdx = x2 base

.Lcol2:                     # loop over rows j of A (r12 times)
    vbroadcastsd (%r8), %ymm6       # broadcast y2[j]

    mov %rdx, %r15                  # r15 = moving x2 pointer
    mov %r12, %r13                  # r13 = n (inner counter over i)

.Lvec2:                             # process 8 indices per iteration
    cmp  $8, %r13
    jl   .Lrem2
    vmovupd   (%r15),     %ymm0
    vmovupd   (%rax),     %ymm1
    vmulpd    %ymm6, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    vmovupd   %ymm0, (%r15)
    vmovupd   32(%r15),   %ymm0
    vmovupd   32(%rax),   %ymm1
    vmulpd    %ymm6, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    vmovupd   %ymm0, 32(%r15)
    add $64, %rax
    add $64, %r15
    sub $8,  %r13
    jmp .Lvec2

.Lrem2:                             # scalar tail (n % 8 indices)
    test %r13, %r13
    jz   .Lnext2
.Lsc2:
    vmovsd    (%r15), %xmm0
    vmovsd    (%rax), %xmm1
    vmulsd    %xmm6,  %xmm1, %xmm1
    vaddsd    %xmm1,  %xmm0, %xmm0
    vmovsd    %xmm0,  (%r15)
    add $8,  %rax
    add $8,  %r15
    dec %r13
    jnz .Lsc2

.Lnext2:
    add $8, %r8             # advance y2 to next element
    # rax already points to the start of the next row of A
    dec %r12
    jnz .Lcol2

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
