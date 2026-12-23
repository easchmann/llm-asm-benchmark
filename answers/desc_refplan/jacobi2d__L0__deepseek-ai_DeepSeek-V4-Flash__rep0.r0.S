    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq %rbx
    pushq %r12
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # halve loop: we do 2*tsteps passes
    leaq (%rdi,%rdi), %rdi          # rdi = 2 * tsteps

    # rbx will hold n*8 (stride in bytes)
    leaq (,%rsi,8), %rbx            # rbx = n * 8

    # r12 will hold the broadcast constant 0.2
    # load from .rodata (placeholder, see below)

    # Instead, move the constant into ymm15 via memory
    vbroadcastsd .Lconst(%rip), %ymm15

    # outer loop over tsteps*2
.Louter:
    # row pointers: i=1 => source=rdx + 8*n, dest=rcx + 8*n
    movq %rdx, %r10                 # r10 = source row i
    addq %rbx, %r10
    movq %rcx, %r11                 # r11 = dest row i
    addq %rbx, %r11
    movq %rdx, %r12                 # r12 = source row i-1
    movq %rdx, %r14
    addq %rbx, %r14
    addq %rbx, %r14
    movq %r14, %r13                 # r13 = source row i+1

    # r8 = i = 1
    movq $1, %r8
    # rax = 1 + ((n-2) & -4)  -- vector upper bound
    leaq -2(%rsi), %rax             # n-2
    andq $-4, %rax
    addq $1, %rax

.Lrow:
    cmpq %rsi, %r8
    jge .Lrow_end ; we do j<n-1 inside so i<n-1 only

    # vector loop columns
    movq $1, %r9                    # j = 1
.Lvec:
    cmpq %rax, %r9
    jge .Lscalar

    vmovupd (%r10,%r9,8), %ymm0     # A[i][j + 0..3]
    vmovupd -8(%r10,%r9,8), %ymm1   # A[i][j-1 + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1    # A[i][j+1 + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r13,%r9,8), %ymm1     # A[i+1][j + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1     # A[i-1][j + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)     # B[i][j + 0..3]

    addq $4, %r9
    jmp .Lvec

.Lscalar:
    cmpq %rsi, %r9
    jge .Lrow_next

    movsd (%r10,%r9,8), %xmm0
    addsd -8(%r10,%r9,8), %xmm0
    addsd 8(%r10,%r9,8), %xmm0
    addsd (%r13,%r9,8), %xmm0
    addsd (%r12,%r9,8), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r11,%r9,8)

    incq %r9
    jmp .Lscalar

.Lrow_next:
    # advance all row pointers
    addq %rbx, %r10
    addq %rbx, %r11
    addq %rbx, %r12
    addq %rbx, %r13
    incq %r8
    jmp .Lrow

.Lrow_end:
    # swap source and dest
    movq %rdx, %r14
    movq %rcx, %rdx
    movq %r14, %rcx

    decq %rdi
    jnz .Louter

    popq %r12
    popq %rbx
    vzeroupper
    ret

.section .rodata
.Lconst:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
