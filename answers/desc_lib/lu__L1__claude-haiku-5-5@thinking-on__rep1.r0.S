    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
# Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
#
# Register map:
#   r12 = n
#   r13 = A base
#   r14 = ipiv base
#   r15 = info
#   r11 = row stride in bytes (n*8)
#   rbx = k
#   rbp = p (pivot row)
#   r9  = row k base pointer (in scale/update)
#   r8  = current row pointer

lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # n
    mov %rsi, %r13              # A
    mov %rdx, %r14              # ipiv
    xor %r15, %r15              # info = 0
    mov %r12, %r11
    shl $3, %r11                # row stride = n*8
    xor %rbx, %rbx              # k = 0

kloop:
    cmp %r12, %rbx
    jge finish

    # r9 = &A[k][k]
    mov %rbx, %rcx
    imul %r11, %rcx
    lea (%r13, %rcx), %r9       # row k base
    mov %rbx, %rax
    shl $3, %rax                # k*8
    add %rax, %r9               # &A[k][k]

    # best = |A[k][k]|, p = k
    mov (%r9), %rax
    shl $1, %rax
    shr $1, %rax
    movq %rax, %xmm1
    mov %rbx, %rbp
    mov %rbx, %rdi              # i = k
    mov %r9, %r8                # r8 = &A[k][k]

pivloop:
    inc %rdi
    cmp %r12, %rdi
    jge pivdone
    add %r11, %r8               # r8 = &A[i][k]
    mov (%r8), %rax
    shl $1, %rax
    shr $1, %rax
    movq %rax, %xmm0            # |A[i][k]|
    ucomisd %xmm1, %xmm0        # xmm0 > xmm1 ?
    jbe pivloop                 # not greater (or unordered): skip
    movapd %xmm0, %xmm1
    mov %rdi, %rbp              # p = i
    jmp pivloop

pivdone:
    mov %rbp, (%r14, %rbx, 8)   # ipiv[k] = p

    # test |A[p][k]| != 0 (NaN counts as nonzero)
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne nonzero
    jp nonzero

    # zero pivot: no swap, no scaling
    test %r15, %r15
    jnz update
    lea 1(%rbx), %r15           # info = k+1
    jmp update

nonzero:
    # swap rows k and p if different
    cmp %rbp, %rbx
    je noswap
    mov %rbx, %rax
    imul %r11, %rax
    add %r13, %rax              # row k base
    mov %rbp, %rcx
    imul %r11, %rcx
    add %r13, %rcx              # row p base
    xor %rdx, %rdx
swaploop:
    mov (%rax, %rdx, 8), %r8
    mov (%rcx, %rdx, 8), %r10
    mov %r10, (%rax, %rdx, 8)
    mov %r8, (%rcx, %rdx, 8)
    inc %rdx
    cmp %r12, %rdx
    jb swaploop
noswap:

    # scale column k below diagonal by pivot A[k][k]
    mov %rbx, %rcx
    imul %r11, %rcx
    lea (%r13, %rcx), %r9       # row k base
    mov %rbx, %rax
    shl $3, %rax                # k*8
    movsd (%r9, %rax), %xmm3    # pivot
    lea (%r9, %rax), %r8        # &A[k][k]
    mov %rbx, %rdi              # i = k
scaleloop:
    inc %rdi
    cmp %r12, %rdi
    jge update
    add %r11, %r8               # &A[i][k]
    movsd (%r8), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r8)
    jmp scaleloop

update:
    # r9 = row k base
    mov %rbx, %rcx
    imul %r11, %rcx
    lea (%r13, %rcx), %r9
    lea 1(%rbx), %rdi           # i = k+1
    mov %r9, %r8                # r8 tracks row i
    mov %rbx, %rax
    shl $3, %rax                # k*8
iloop:
    cmp %r12, %rdi
    jge knext
    add %r11, %r8               # row i base
    movsd (%r8, %rax), %xmm0    # l = A[i][k]
    lea 1(%rbx), %rdx           # j = k+1
jloop:
    cmp %r12, %rdx
    jge jdone
    movsd (%r9, %rdx, 8), %xmm1 # A[k][j]
    mulsd %xmm0, %xmm1          # l * A[k][j]
    movsd (%r8, %rdx, 8), %xmm2 # A[i][j]
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rdx, 8)
    inc %rdx
    jmp jloop
jdone:
    inc %rdi
    jmp iloop

knext:
    inc %rbx
    jmp kloop

finish:
    mov %r15, %rax              # return info
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
