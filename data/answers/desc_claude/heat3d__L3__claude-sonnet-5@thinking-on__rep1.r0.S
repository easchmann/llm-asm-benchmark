# heat3d.S
# void heat3d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, x86-64 Linux, SysV ABI.
# No calls to other functions. Uses SSE2 scalar double instructions.

.section .rodata
.align 8
.Lc025:
    .double 0.25
.Lc0125:
    .double 0.125

.text

# SWEEP SRCREG, DSTREG
# Performs one full sweep: for every interior point (i,j,k) in [1,n-2]^3,
#   dst[i,j,k] = 0.25*src[i,j,k] + 0.125*(sum of the 6 axis neighbours of src)
#
# Persistent registers used (set up by caller of this macro, i.e. heat3d):
#   r12 = n*n*8   (i-stride in bytes)
#   r13 = -n*n*8
#   r14 = n*8     (j-stride in bytes)
#   r15 = -n*8
#   rbx = n-2     (loop trip count for i, j, k)
#   xmm14 = 0.25
#   xmm15 = 0.125
#
# Scratch registers used locally: rax, rcx, rdx, rsi, rdi, r10, r11, xmm0-xmm2
.macro SWEEP SRCREG, DSTREG
    # D = DST - SRC  (constant offset between the two arrays' elements)
    mov \DSTREG, %rsi
    sub \SRCREG, %rsi

    # p_i = SRC + n2b   (points at element (1,0,0))
    lea (\SRCREG, %r12, 1), %rdi
    mov %rbx, %rcx              # i_counter = n-2
.Li\@:
    # p_j = p_i + nb   (points at element (i,1,0))
    lea (%rdi, %r14, 1), %rdx
    mov %rbx, %r10              # j_counter = n-2
.Lj\@:
    # p_k = p_j + 8    (points at element (i,j,1))
    lea 8(%rdx), %rax
    mov %rbx, %r11              # k_counter = n-2
.Lk\@:
    movsd (%rax), %xmm0
    mulsd %xmm14, %xmm0         # xmm0 = 0.25 * mid

    movsd (%rax, %r12, 1), %xmm1   # i+1
    addsd (%rax, %r13, 1), %xmm1   # + i-1
    movsd (%rax, %r14, 1), %xmm2   # j+1
    addsd (%rax, %r15, 1), %xmm2   # + j-1
    addsd %xmm2, %xmm1
    movsd 8(%rax), %xmm2           # k+1
    addsd -8(%rax), %xmm2          # + k-1
    addsd %xmm2, %xmm1             # xmm1 = sum of 6 neighbours
    mulsd %xmm15, %xmm1            # xmm1 = 0.125 * sum
    addsd %xmm1, %xmm0             # xmm0 = result

    movsd %xmm0, (%rax, %rsi, 1)   # store into dst (dst_ptr = p_k + D)

    add $8, %rax
    dec %r11
    jnz .Lk\@

    add %r14, %rdx
    dec %r10
    jnz .Lj\@

    add %r12, %rdi
    dec %rcx
    jnz .Li\@
.endm

.globl heat3d
.type heat3d,@function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov %rdi, %rbp          # rbp = tsteps (loop counter)
    mov %rdx, %r8           # r8 = A pointer (constant)
    mov %rcx, %r9           # r9 = B pointer (constant)

    # n2b = n*n*8 ; negn2b = -n*n*8
    mov %rsi, %rax
    imul %rsi, %rax
    shl $3, %rax
    mov %rax, %r12
    neg %rax
    mov %rax, %r13

    # nb = n*8 ; negnb = -n*8
    mov %rsi, %rax
    shl $3, %rax
    mov %rax, %r14
    neg %rax
    mov %rax, %r15

    # nm2 = n - 2 (interior loop trip count)
    lea -2(%rsi), %rbx

    movsd .Lc025(%rip), %xmm14
    movsd .Lc0125(%rip), %xmm15

    test %rbp, %rbp
    jz .Ldone

.Lt_loop:
    SWEEP %r8, %r9          # A -> B
    SWEEP %r9, %r8          # B -> A
    dec %rbp
    jnz .Lt_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size heat3d, .-heat3d
