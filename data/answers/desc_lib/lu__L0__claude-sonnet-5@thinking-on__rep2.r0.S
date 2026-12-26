/* x86-64 AT&T syntax, GNU assembler, SysV ABI
 * long lu(long n, double *A, long *ipiv)
 *
 * rdi = n, rsi = A, rdx = ipiv
 */

    .section .rodata
    .align 16
abs_mask:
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

    mov %rdi, %r12      # n
    mov %rsi, %r13      # A
    mov %rdx, %r14      # ipiv
    xor %r15, %r15      # info = 0
    xor %rbx, %rbx      # k = 0

.Lk_loop:
    cmp %r12, %rbx
    jge .Ldone

    mov %rbx, %r8        # p = k

    mov %rbx, %rax
    inc %rax             # i = k+1
.Lpivot_loop:
    cmp %r12, %rax
    jge .Lpivot_done

    mov %rax, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    lea (%r13,%rcx,8), %r9
    movsd (%r9), %xmm0
    andpd abs_mask(%rip), %xmm0

    mov %r8, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    lea (%r13,%rcx,8), %r10
    movsd (%r10), %xmm1
    andpd abs_mask(%rip), %xmm1

    ucomisd %xmm1, %xmm0
    jbe .Lno_update
    mov %rax, %r8
.Lno_update:
    inc %rax
    jmp .Lpivot_loop
.Lpivot_done:

    mov %r8, (%r14,%rbx,8)   # ipiv[k] = p

    # check A[p*n+k] != 0
    mov %r8, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    lea (%r13,%rcx,8), %r9
    movsd (%r9), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lzero_pivot

    cmp %rbx, %r8
    je .Lno_swap

    mov %rbx, %rax
    imul %r12, %rax       # k*n
    mov %r8, %rdx
    imul %r12, %rdx        # p*n
    xor %rcx, %rcx         # j = 0
.Lswap_loop:
    cmp %r12, %rcx
    jge .Lswap_done
    mov %rax, %r9
    add %rcx, %r9
    lea (%r13,%r9,8), %r9
    mov %rdx, %r10
    add %rcx, %r10
    lea (%r13,%r10,8), %r10
    movsd (%r9), %xmm2
    movsd (%r10), %xmm3
    movsd %xmm3, (%r9)
    movsd %xmm2, (%r10)
    inc %rcx
    jmp .Lswap_loop
.Lswap_done:

.Lno_swap:
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax          # k*n+k
    lea (%r13,%rax,8), %r9
    movsd (%r9), %xmm4       # pivot diagonal value

    mov %rbx, %rax
    inc %rax                 # i = k+1
.Ldiv_loop:
    cmp %r12, %rax
    jge .Ldiv_done
    mov %rax, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    lea (%r13,%rcx,8), %r9
    movsd (%r9), %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (%r9)
    inc %rax
    jmp .Ldiv_loop
.Ldiv_done:
    jmp .Lafter_pivot

.Lzero_pivot:
    test %r15, %r15
    jnz .Lafter_pivot
    lea 1(%rbx), %r15

.Lafter_pivot:

    # base_k = k*n
    mov %rbx, %r11
    imul %r12, %r11

    mov %rbx, %rax
    inc %rax                  # i = k+1
.Lupd_i:
    cmp %r12, %rax
    jge .Lupd_i_done

    mov %rax, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    lea (%r13,%rcx,8), %r9
    movsd (%r9), %xmm5         # A[i*n+k]

    mov %rax, %r10
    imul %r12, %r10            # base_i = i*n

    mov %rbx, %rcx
    inc %rcx                   # j = k+1
.Lupd_j:
    cmp %r12, %rcx
    jge .Lupd_j_done

    mov %r11, %r9
    add %rcx, %r9
    lea (%r13,%r9,8), %r9       # addr A[k*n+j]
    movsd (%r9), %xmm0

    mov %r10, %r9
    add %rcx, %r9
    lea (%r13,%r9,8), %r9       # addr A[i*n+j]
    movsd (%r9), %xmm1

    mulsd %xmm5, %xmm0
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r9)

    inc %rcx
    jmp .Lupd_j
.Lupd_j_done:

    inc %rax
    jmp .Lupd_i
.Lupd_i_done:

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
