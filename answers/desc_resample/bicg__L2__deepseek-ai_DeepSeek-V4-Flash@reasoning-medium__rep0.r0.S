/* bicg.s - x86-64 assembly implementation of bicg (AT&T syntax) */
/* Compute s = A^T r and q = A p, with A row-major n x m */

    .text
    .globl  bicg

# void bicg(long m, long n, const double *A, double *s,
#           double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s
# r8 = q, r9 = p, 8(%rsp) = r

bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    # r8 = q (kept in caller-saved, not modified)
    # r9 = p (kept in caller-saved, base for pointer)
    movq    8(%rsp), %r10       # r (vector, length n)

    # ---------------------------
    # Initialize s[0..m-1] to 0
    # ---------------------------
    xorl    %ebx, %ebx          # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # all zeros
    movq    %r15, %rcx          # use rcx as s pointer
.Linit_loop:
    movq    %r12, %rax
    subq    %rbx, %rax          # remaining = m - j
    cmpq    $4, %rax
    jl      .Linit_remainder
    vmovupd %ymm0, (%rcx)       # zero 4 doubles
    addq    $32, %rcx
    addq    $4, %rbx
    jmp     .Linit_loop
.Linit_remainder:
    cmpq    %r12, %rbx
    jge     .Linit_done
    movsd   %xmm0, (%rcx)       # zero one double
    addq    $8, %rcx
    incq    %rbx
    jmp     .Linit_remainder
.Linit_done:

    # ---------------------------
    # Outer loop over rows i = 0..n-1
    # ---------------------------
    xorl    %ebx, %ebx          # i = 0
.Louter:
    cmpq    %r13, %rbx
    jge     .Ldone

    # Load r[i] and broadcast to all lanes
    movsd   (%r10,%rbx,8), %xmm0   # xmm0 = r[i]
    vbroadcastsd %xmm0, %ymm1      # ymm1 = [r[i],r[i],r[i],r[i]]

    # Zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2    # vector accumulator for q[i]
    vxorpd  %xmm7, %xmm7, %xmm7    # scalar remainder accumulator

    # Compute row pointer A_row = A + i*m*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r11             # r11 = A + i*m*8 (row base)

    # Reset pointers for current row
    movq    %r9, %rdx              # rdx = p
    movq    %r15, %rcx             # rcx = s

    xorl    %ebp, %ebp             # j = 0

    # ---------------------------
    # Inner loop over j, 4 columns at a time
    # ---------------------------
.Linner:
    movq    %r12, %rax
    subq    %rbp, %rax             # remaining = m - j
    cmpq    $4, %rax
    jl      .Linner_remainder

    # Load A[4], p[4]
    vmovupd (%r11), %ymm3          # A row chunk
    vmovupd (%rdx), %ymm4          # p chunk

    # q accumulation: ymm2 += A * p
    vmulpd  %ymm3, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # s update: s += A * r[i]
    vmovupd (%rcx), %ymm5          # current s chunk
    vmulpd  %ymm3, %ymm1, %ymm6    # A * r[i]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)

    # Advance by 4 doubles
    addq    $32, %r11
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $4, %rbp
    jmp     .Linner

    # ---------- remainder (0..3 columns) ----------
.Linner_remainder:
    cmpq    %r12, %rbp
    jge     .Linner_done
    # one scalar element
    movsd   (%r11), %xmm3          # a = A[i][j]
    movsd   (%rdx), %xmm4          # p[j]
    # q scalar acc
    vmulsd  %xmm3, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    # s scalar update
    movsd   (%rcx), %xmm5          # s[j]
    vmulsd  %xmm3, %xmm0, %xmm6    # a * r[i]
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   %xmm5, (%rcx)
    # advance
    addq    $8, %r11
    addq    $8, %rdx
    addq    $8, %rcx
    incq    %rbp
    jmp     .Linner_remainder

.Linner_done:
    # Reduce vector accumulator ymm2 to scalar and add remainder acc
    vextractf128 $1, %ymm2, %xmm3  # high 128 bits
    vaddpd  %xmm2, %xmm3, %xmm2    # low+high (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm2    # horizontal sum -> [sum, sum]
    vaddsd  %xmm7, %xmm2, %xmm2    # add scalar remainder
    vmovsd  %xmm2, (%r8,%rbx,8)    # q[i] = result

    incq    %rbx
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
