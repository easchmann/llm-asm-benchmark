# long lu(long n, double *A, long *ipiv)
#
# rdi = n
# rsi = A
# rdx = ipiv
#
# Persistent registers across the whole function:
#   rbx = n*8           (row stride in bytes)
#   r12 = k
#   r13 = info
#   r14 = row k base pointer (&A[k][0]), recomputed each outer iteration
#   rcx = k*8, recomputed each outer iteration

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx
    shl  $3, %rbx            # rbx = n*8

    xor  %r13, %r13          # info = 0
    xor  %r12, %r12          # k = 0

.Louter:
    cmp  %rdi, %r12
    jge  .Ldone

    mov  %r12, %rcx
    shl  $3, %rcx            # rcx = k*8

    mov  %r12, %rax
    imul %rbx, %rax
    add  %rsi, %rax
    mov  %rax, %r14          # r14 = &A[k][0]

    # --- pivot search ---
    mov  %r12, %r10          # p = k
    movsd (%r14,%rcx), %xmm0
    andpd .Labsmask(%rip), %xmm0   # maxval = fabs(A[k][k])

    mov  %r12, %r11
    inc  %r11                # i = k+1
.Lpivot_loop:
    cmp  %rdi, %r11
    jge  .Lpivot_done
    mov  %r11, %rax
    imul %rbx, %rax
    add  %rcx, %rax
    movsd (%rsi,%rax), %xmm1
    andpd .Labsmask(%rip), %xmm1
    comisd %xmm0, %xmm1
    jbe  .Lpivot_next
    movsd %xmm1, %xmm0
    mov  %r11, %r10
.Lpivot_next:
    inc  %r11
    jmp  .Lpivot_loop
.Lpivot_done:

    mov  %r10, (%rdx,%r12,8) # ipiv[k] = p

    # --- check A[p][k] != 0 ---
    mov  %r10, %rax
    imul %rbx, %rax
    add  %rcx, %rax
    movsd (%rsi,%rax), %xmm2
    pxor %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jne  .Lnonzero

    # A[p][k] == 0
    test %r13, %r13
    jnz  .Lafter_update_prep
    lea  1(%r12), %r13
    jmp  .Lafter_update_prep

.Lnonzero:
    cmp  %r10, %r12
    je   .Lno_swap

    mov  %r10, %rax
    imul %rbx, %rax
    add  %rsi, %rax
    mov  %rax, %r15          # r15 = &A[p][0]

    xor  %r8, %r8             # j = 0
.Lswap_loop:
    cmp  %rdi, %r8
    jge  .Lswap_done
    mov  %r8, %rax
    shl  $3, %rax
    movsd (%r14,%rax), %xmm4
    movsd (%r15,%rax), %xmm5
    movsd %xmm5, (%r14,%rax)
    movsd %xmm4, (%r15,%rax)
    inc  %r8
    jmp  .Lswap_loop
.Lswap_done:
.Lno_swap:

    movsd (%r14,%rcx), %xmm6   # pivot = A[k][k] (post-swap)

    mov  %r12, %r11
    inc  %r11                 # i = k+1
.Ldiv_loop:
    cmp  %rdi, %r11
    jge  .Ldiv_done
    mov  %r11, %rax
    imul %rbx, %rax
    add  %rcx, %rax
    movsd (%rsi,%rax), %xmm7
    divsd %xmm6, %xmm7
    movsd %xmm7, (%rsi,%rax)
    inc  %r11
    jmp  .Ldiv_loop
.Ldiv_done:

.Lafter_update_prep:
    # --- update trailing submatrix ---
    mov  %r12, %r11
    inc  %r11                 # i = k+1
.Lupdate_i:
    cmp  %rdi, %r11
    jge  .Lupdate_done

    mov  %r11, %rax
    imul %rbx, %rax
    add  %rsi, %rax
    mov  %rax, %r9            # r9 = &A[i][0]

    movsd (%r9,%rcx), %xmm0    # aik = A[i][k]

    mov  %r12, %r8
    inc  %r8                   # j = k+1
.Lupdate_j:
    cmp  %rdi, %r8
    jge  .Lupdate_j_done
    mov  %r8, %rax
    shl  $3, %rax
    movsd (%r14,%rax), %xmm1   # A[k][j]
    mulsd %xmm0, %xmm1
    movsd (%r9,%rax), %xmm2    # A[i][j]
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r9,%rax)
    inc  %r8
    jmp  .Lupdate_j
.Lupdate_j_done:
    inc  %r11
    jmp  .Lupdate_i
.Lupdate_done:

    inc  %r12
    jmp  .Louter

.Ldone:
    mov  %r13, %rax
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size lu,.-lu
