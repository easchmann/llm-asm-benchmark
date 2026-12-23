# heat3d: 3D heat stencil, x86-64 System V, GNU as (AT&T syntax).
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each sweep reads src and writes the interior of dst; boundaries of dst are
# never written. The two arrays are swapped after each sweep, so 2*tsteps
# sweeps (A->B, B->A, ...) perform tsteps full Jacobi-style time steps.
#
# Register use:
#   rdx = P = n*n*8 (bytes per i-plane)
#   r15 = S = n*8   (bytes per j-row)
#   r14 = n-2       (last interior index)
#   r11 = i, r12 = j, r13 = k
#   r8  = remaining sweeps
#   r9  = src base, r10 = dst base
#   rbp = byte offset of row (i,j), rsi = byte offset of element (i,j,k)
#   xmm0 = 0.125, xmm1 = 2.0

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi
    jle .Lret
    cmp $3, %rsi
    jl .Lret

    mov %rdi, %r8
    shl $1, %r8                 # r8 = 2*tsteps sweeps

    mov %rdx, %r9               # src = A
    mov %rcx, %r10              # dst = B

    mov %rsi, %r14
    sub $2, %r14                # r14 = n-2

    mov %rsi, %r15
    shl $3, %r15                # r15 = n*8

    mov %rsi, %rdx
    imul %rsi, %rdx
    shl $3, %rdx                # rdx = n*n*8

    mov $0x3FC0000000000000, %rax   # 0.125
    movq %rax, %xmm0
    mov $0x4000000000000000, %rax   # 2.0
    movq %rax, %xmm1

.Lsweep:
    test %r8, %r8
    jz .Lret

    mov $1, %r11                # i = 1
.Li:
    mov $1, %r12                # j = 1
.Lj:
    # rbp = i*P + j*S
    mov %r11, %rbp
    imul %rdx, %rbp
    mov %r12, %rcx
    imul %r15, %rcx
    add %rcx, %rbp

    mov $1, %r13                # k = 1
.Lk:
    lea (%rbp,%r13,8), %rsi     # rsi = byte offset of (i,j,k)

    # ---- i-direction ----
    lea (%rsi,%rdx), %rax       # offset of (i+1,j,k)
    movsd (%r9,%rax), %xmm2     # A[i+1]
    movsd (%r9,%rsi), %xmm3     # C = A[i]
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5          # 2C
    subsd %xmm5, %xmm2          # A[i+1] - 2C
    mov %rsi, %rax
    sub %rdx, %rax              # offset of (i-1,j,k)
    movsd (%r9,%rax), %xmm4     # A[i-1]
    addsd %xmm4, %xmm2          # A[i+1] - 2C + A[i-1]
    mulsd %xmm0, %xmm2          # Ti * 0.125

    # ---- j-direction ----
    lea (%rsi,%r15), %rax       # offset of (i,j+1,k)
    movsd (%r9,%rax), %xmm6     # A[j+1]
    subsd %xmm5, %xmm6          # A[j+1] - 2C
    mov %rsi, %rax
    sub %r15, %rax              # offset of (i,j-1,k)
    movsd (%r9,%rax), %xmm4     # A[j-1]
    addsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6          # Tj * 0.125

    # ---- k-direction ----
    movsd 8(%r9,%rsi), %xmm7    # A[k+1]
    subsd %xmm5, %xmm7          # A[k+1] - 2C
    movsd -8(%r9,%rsi), %xmm4   # A[k-1]
    addsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7          # Tk * 0.125

    # ---- combine: ((Ti + Tj) + Tk) + C ----
    addsd %xmm6, %xmm2
    addsd %xmm7, %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%rsi)    # dst[i,j,k]

    inc %r13
    cmp %r14, %r13
    jle .Lk

    inc %r12
    cmp %r14, %r12
    jle .Lj

    inc %r11
    cmp %r14, %r11
    jle .Li

    # swap src and dst for the next sweep
    xchg %r9, %r10
    dec %r8
    jmp .Lsweep

.Lret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
