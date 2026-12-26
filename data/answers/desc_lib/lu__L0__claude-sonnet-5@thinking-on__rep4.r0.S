.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv
    xor %r15, %r15          # info = 0

    xor %rbx, %rbx           # k = 0
.Lk_loop:
    cmp %r12, %rbx
    jge .Ldone

    mov %rbx, %r8             # p = k
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm2
    andpd .Labs_mask(%rip), %xmm2   # current best |value|

    lea 1(%rbx), %r9          # i = k+1
.Lpivot_loop:
    cmp %r12, %r9
    jge .Lpivot_done
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm0
    andpd .Labs_mask(%rip), %xmm0
    comisd %xmm2, %xmm0
    jbe .Lpivot_no_update
    movapd %xmm0, %xmm2
    mov %r9, %r8
.Lpivot_no_update:
    inc %r9
    jmp .Lpivot_loop
.Lpivot_done:

    mov %r8, (%r14,%rbx,8)      # ipiv[k] = p

    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r11     # row_k_ptr = &A[k*n]

    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx     # &A[p*n+k]
    movsd (%rcx), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lzero_case

.Lnonzero_case:
    cmp %r8, %rbx
    je .Lskip_swap
    mov %r8, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %rdi     # row_p_ptr
    mov %r11, %rsi              # row_k_ptr
    xor %rcx, %rcx
.Lswap_loop:
    cmp %r12, %rcx
    jge .Lswap_done
    movsd (%rsi,%rcx,8), %xmm0
    movsd (%rdi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp .Lswap_loop
.Lswap_done:
.Lskip_swap:
    movsd (%r11,%rbx,8), %xmm3  # pivot = A[k*n+k] (after potential swap)
    lea 1(%rbx), %r9
.Ldiv_loop:
    cmp %r12, %r9
    jge .Ldiv_done
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %r10
    movsd (%r10), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r10)
    inc %r9
    jmp .Ldiv_loop
.Ldiv_done:
    jmp .Lupdate_step

.Lzero_case:
    test %r15, %r15
    jnz .Lupdate_step
    lea 1(%rbx), %r15

.Lupdate_step:
    lea 1(%rbx), %r9
.Lupdate_i_loop:
    cmp %r12, %r9
    jge .Lupdate_i_done
    mov %r9, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %rsi     # row_i_ptr
    movsd (%rsi,%rbx,8), %xmm4   # A[i*n+k]
    lea 1(%rbx), %rcx
.Lupdate_j_loop:
    cmp %r12, %rcx
    jge .Lupdate_j_done
    movsd (%r11,%rcx,8), %xmm0   # A[k*n+j]
    mulsd %xmm4, %xmm0
    movsd (%rsi,%rcx,8), %xmm1   # A[i*n+j]
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    inc %rcx
    jmp .Lupdate_j_loop
.Lupdate_j_done:
    inc %r9
    jmp .Lupdate_i_loop
.Lupdate_i_done:

    inc %rbx
    jmp .Lk_loop

.Ldone:
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size lu, .-lu
