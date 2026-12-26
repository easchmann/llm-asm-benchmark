# heat3d: 3-D heat stencil, x86-64 System V, GNU as (AT&T syntax)
#   void heat3d(long tsteps, long n, double *A, double *B)
#
# Registers:
#   r12 = current source base     r13 = current destination base
#   r14 = sweeps remaining (2*tsteps, source/destination swap each sweep)
#   r15 = n                       rbx = n*8 (row stride in bytes)
#   rbp = n*n*8 (plane stride)    r11 = n-1 (loop limit)
#   rdi = -rbx                    rdx = -rbp
#   r8  = i, r9 = j, r10 = k      rax = byte offset of (i,j,k)
#   rsi = source pointer to (i,j,k)
#   xmm15 = 0.125
#
# Each sweep reads src and writes the interior of dst. Because the
# source/destination pointers are swapped after every sweep and the
# sweep count is even, the final result lands in A.

    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r12              # src = A
    mov     %rcx, %r13              # dst = B
    mov     %rsi, %r15              # n

    lea     (%rdi,%rdi), %r14       # 2*tsteps sweeps
    test    %r14, %r14
    jle     .Ldone

    lea     (,%r15,8), %rbx         # rbx = n*8
    mov     %rbx, %rbp
    imul    %r15, %rbp              # rbp = n*n*8
    lea     -1(%r15), %r11          # r11 = n-1

    mov     %rbx, %rdi
    neg     %rdi                    # rdi = -n*8
    mov     %rbp, %rdx
    neg     %rdx                    # rdx = -n*n*8

    movabs  $0x3FC0000000000000, %rcx   # 0.125
    movq    %rcx, %xmm15

.Lsweep:
    mov     $1, %r8                 # i = 1
.Li:
    mov     $1, %r9                 # j = 1
.Lj:
    mov     %r8, %rax
    imul    %rbp, %rax              # i * n*n*8
    mov     %r9, %rcx
    imul    %rbx, %rcx              # j * n*8
    add     %rcx, %rax
    add     $8, %rax                # k = 1 byte offset
    mov     $1, %r10                # k = 1
.Lk:
    lea     (%r12,%rax), %rsi       # source center (i,j,k)

    movsd   (%rsi), %xmm0           # c = A(i,j,k)
    movapd  %xmm0, %xmm2
    addsd   %xmm0, %xmm2            # 2c

    # i-axis: ti = 0.125*((A(i-1) - 2c) + A(i+1))
    movsd   (%rsi,%rdx), %xmm4
    subsd   %xmm2, %xmm4
    addsd   (%rsi,%rbp), %xmm4
    mulsd   %xmm15, %xmm4

    # j-axis: tj = 0.125*((A(j-1) - 2c) + A(j+1))
    movsd   (%rsi,%rdi), %xmm3
    subsd   %xmm2, %xmm3
    addsd   (%rsi,%rbx), %xmm3
    mulsd   %xmm15, %xmm3

    # k-axis: tk = 0.125*((A(k-1) - 2c) + A(k+1))
    movsd   -8(%rsi), %xmm1
    subsd   %xmm2, %xmm1
    addsd   8(%rsi), %xmm1
    mulsd   %xmm15, %xmm1

    addsd   %xmm3, %xmm4            # ti + tj
    addsd   %xmm1, %xmm4            # + tk
    addsd   %xmm0, %xmm4            # + c

    movsd   %xmm4, (%r13,%rax)      # dst(i,j,k)

    add     $8, %rax
    inc     %r10
    cmp     %r11, %r10
    jl      .Lk

    inc     %r9
    cmp     %r11, %r9
    jl      .Lj

    inc     %r8
    cmp     %r11, %r8
    jl      .Li

    xchg    %r12, %r13              # swap source and destination
    dec     %r14
    jnz     .Lsweep

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
