# jacobi2d.S
# void jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 SysV ABI.

.macro STENCIL src, dst
    mov $1, %rcx
1:
    cmp %rbx, %rcx
    jge 2f

    mov %rcx, %rax
    imul %r12, %rax           # rax = i*n
    lea (\src,%rax,8), %r9    # r9  = src row i   (col 0)
    lea (\dst,%rax,8), %r11   # r11 = dst row i   (col 0)

    mov %rax, %rdi
    sub %r12, %rdi             # rdi = (i-1)*n
    lea (\src,%rdi,8), %r8     # r8  = src row i-1 (col 0)

    mov %rax, %rsi
    add %r12, %rsi              # rsi = (i+1)*n
    lea (\src,%rsi,8), %r10      # r10 = src row i+1 (col 0)

    mov $1, %rdx
5:
    mov %rbx, %rax
    sub %rdx, %rax
    cmp $4, %rax
    jl 6f

    vmovupd (%r9,%rdx,8), %ymm2
    vmovupd -8(%r9,%rdx,8), %ymm3
    vmovupd 8(%r9,%rdx,8), %ymm4
    vmovupd (%r8,%rdx,8), %ymm5
    vmovupd (%r10,%rdx,8), %ymm6

    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2

    vmovupd %ymm2, (%r11,%rdx,8)

    add $4, %rdx
    jmp 5b
6:
7:
    cmp %rbx, %rdx
    jge 8f

    movsd (%r9,%rdx,8), %xmm2
    movsd -8(%r9,%rdx,8), %xmm3
    addsd %xmm3, %xmm2
    movsd 8(%r9,%rdx,8), %xmm3
    addsd %xmm3, %xmm2
    movsd (%r8,%rdx,8), %xmm3
    addsd %xmm3, %xmm2
    movsd (%r10,%rdx,8), %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2

    movsd %xmm2, (%r11,%rdx,8)

    inc %rdx
    jmp 7b
8:
    inc %rcx
    jmp 1b
2:
.endm

    .text
    .globl jacobi2d
    .type jacobi2d,@function
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # r15 = tsteps
    mov %rsi, %r12          # r12 = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B

    lea -1(%r12), %rbx      # rbx = n-1  (exclusive bound for i and j)

    test %r15, %r15
    jle .Ldone

    vbroadcastsd .LC0(%rip), %ymm0   # ymm0 = {0.2,0.2,0.2,0.2}; xmm0 low = 0.2

.Lt_loop:
    STENCIL %r13, %r14      # B = f(A)
    STENCIL %r14, %r13      # A = f(B)
    dec %r15
    jnz .Lt_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
