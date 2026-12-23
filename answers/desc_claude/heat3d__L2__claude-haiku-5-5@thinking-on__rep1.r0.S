# heat3d: explicit 3-D heat stencil, x86-64 SysV, GNU as (AT&T syntax)
#
#   void heat3d(long tsteps, long n, double *A, double *B);
#
# Each sweep updates the interior of one array from the other:
#   out = c + 0.125 * ((xp - 2c + xm) + (yp - 2c + ym) + (zp - 2c + zm))
# Sweeps alternate A->B, B->A for 2*tsteps sweeps, so the result ends in A.
# Boundary elements are never written. Uses SSE2 (2 doubles per step over k)
# with a scalar tail. No calls are made.

    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi
    jle  .Ldone                  # tsteps <= 0: nothing to do

    lea  (%rdi,%rdi), %r12       # r12 = 2*tsteps sweeps remaining
    mov  %rsi, %r13              # r13 = n
    mov  %rdx, %r14              # r14 = src base (A)
    mov  %rcx, %r15              # r15 = dst base (B)
    lea  -2(%r13), %rbx          # rbx = m = n-2 (interior count per axis)
    lea  (,%r13,8), %rbp         # rbp = row stride in bytes (n*8)
    mov  %r13, %rax
    imul %r13, %rax              # rax = n*n
    lea  (,%rax,8), %r8          # r8  = plane stride in bytes (n*n*8)

    mov  %r8, %rdx
    neg  %rdx                    # rdx = -plane stride
    mov  %rbp, %r11
    neg  %r11                    # r11 = -row stride

    mov  $0x3FC0000000000000, %rax   # 0.125
    movq %rax, %xmm6
    unpcklpd %xmm6, %xmm6            # broadcast 0.125 into both lanes

.Lsweep:
    mov  $1, %r9                 # i = 1
.Li:
    mov  $1, %r10                # j = 1
.Lj:
    # rsi = src + i*plane + j*row + 8   (element (i, j, 1))
    mov  %r9, %rax
    imul %r8, %rax
    lea  (%r14,%rax), %rsi
    mov  %r10, %rax
    imul %rbp, %rax
    add  %rax, %rsi
    add  $8, %rsi

    # rdi = dst + i*plane + j*row + 8
    mov  %r9, %rax
    imul %r8, %rax
    lea  (%r15,%rax), %rdi
    mov  %r10, %rax
    imul %rbp, %rax
    add  %rax, %rdi
    add  $8, %rdi

    mov  %rbx, %rcx
    shr  $1, %rcx                # rcx = number of k-pairs
    jz   .Lrem

    # ---- packed loop: two k values per iteration ----
.Lk2:
    movupd (%rsi), %xmm0         # c  = A[i,j,k..k+1]
    movapd %xmm0, %xmm1
    addpd  %xmm0, %xmm1          # 2c

    movupd (%rsi,%r8), %xmm2     # xp
    subpd  %xmm1, %xmm2          # xp - 2c
    movupd (%rsi,%rdx), %xmm3    # xm
    addpd  %xmm3, %xmm2          # Di = (xp - 2c) + xm

    movupd (%rsi,%rbp), %xmm4    # yp
    subpd  %xmm1, %xmm4
    movupd (%rsi,%r11), %xmm3    # ym
    addpd  %xmm3, %xmm4          # Dj

    addpd  %xmm4, %xmm2          # Di + Dj

    movupd 8(%rsi), %xmm5        # zp
    subpd  %xmm1, %xmm5
    movupd -8(%rsi), %xmm3       # zm
    addpd  %xmm3, %xmm5          # Dk

    addpd  %xmm5, %xmm2          # (Di + Dj) + Dk
    mulpd  %xmm6, %xmm2          # 0.125 * sum
    addpd  %xmm0, %xmm2          # c + 0.125 * sum
    movupd %xmm2, (%rdi)

    add  $16, %rsi
    add  $16, %rdi
    dec  %rcx
    jnz  .Lk2

    # ---- scalar tail: one remaining k when m is odd ----
.Lrem:
    test $1, %bl
    jz   .Lnextj

    movsd  (%rsi), %xmm0         # c
    movapd %xmm0, %xmm1
    addsd  %xmm0, %xmm1          # 2c

    movsd  (%rsi,%r8), %xmm2
    subsd  %xmm1, %xmm2
    addsd  (%rsi,%rdx), %xmm2    # Di

    movsd  (%rsi,%rbp), %xmm4
    subsd  %xmm1, %xmm4
    addsd  (%rsi,%r11), %xmm4    # Dj

    addsd  %xmm4, %xmm2

    movsd  8(%rsi), %xmm5
    subsd  %xmm1, %xmm5
    addsd  -8(%rsi), %xmm5       # Dk

    addsd  %xmm5, %xmm2
    mulsd  %xmm6, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%rdi)

.Lnextj:
    inc  %r10
    cmp  %rbx, %r10
    jle  .Lj

    inc  %r9
    cmp  %rbx, %r9
    jle  .Li

    # Swap roles of A and B for the next sweep.
    xchg %r14, %r15
    dec  %r12
    jnz  .Lsweep

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
