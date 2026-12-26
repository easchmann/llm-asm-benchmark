/* x86-64 AT&T syntax, SysV ABI, GNU assembler
 * long lu(long n, double *A, long *ipiv)
 *
 * Args: rdi = n, rsi = A, rdx = ipiv
 */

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

    mov  %rdi, %r12        /* r12 = n */
    mov  %rsi, %r13        /* r13 = A */
    mov  %rdx, %r14        /* r14 = ipiv */
    lea  (,%r12,8), %r8    /* r8 = n*8 = bytes per row */
    xor  %r15, %r15        /* info = 0 */
    xor  %rbx, %rbx        /* k = 0 */

.Lkloop:
    cmp  %r12, %rbx
    jge  .Ldone

    /* rowK = A + k*rowbytes */
    mov  %rbx, %rax
    imul %r8, %rax
    add  %r13, %rax
    mov  %rax, %r9         /* r9 = rowK pointer */

    /* pivot search: p=k, maxval=|A[k][k]| */
    mov  %rbx, %rdx
    lea  (%r9,%rbx,8), %rcx
    movsd (%rcx), %xmm0
    andpd .Labsmask(%rip), %xmm0

    mov  %r9, %r11
    add  %r8, %r11
    mov  %rbx, %r10
    inc  %r10
.Lpivloop:
    cmp  %r12, %r10
    jge  .Lpivdone
    lea  (%r11,%rbx,8), %rcx
    movsd (%rcx), %xmm1
    andpd .Labsmask(%rip), %xmm1
    comisd %xmm0, %xmm1
    jbe  .Lpivskip
    movsd %xmm1, %xmm0
    mov  %r10, %rdx
.Lpivskip:
    add  %r8, %r11
    inc  %r10
    jmp  .Lpivloop
.Lpivdone:

    mov  %rdx, (%r14,%rbx,8)   /* ipiv[k] = p */

    /* rowP = A + p*rowbytes */
    mov  %rdx, %rax
    imul %r8, %rax
    add  %r13, %rax
    mov  %rax, %rdi            /* r11 = rowP pointer */

    lea  (%rdi,%rbx,8), %rcx
    movsd (%rcx), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne  .Lnonzero

    /* A[p][k] == 0 */
    test %r15, %r15
    jnz  .Lupdate
    lea  1(%rbx), %r15
    jmp  .Lupdate

.Lnonzero:
    /* swap rows k and p, all n columns */
    mov  %r9, %rsi
    mov  %rdi, %rcx
    mov  %r12, %r10
.Lswaploop:
    test %r10, %r10
    jz   .Lswapdone
    movsd (%rsi), %xmm1
    movsd (%rcx), %xmm2
    movsd %xmm2, (%rsi)
    movsd %xmm1, (%rcx)
    add  $8, %rsi
    add  $8, %rcx
    dec  %r10
    jmp  .Lswaploop
.Lswapdone:

    /* divide rows below by new A[k][k] */
    lea  (%r9,%rbx,8), %rcx
    movsd (%rcx), %xmm3

    mov  %r9, %r11
    add  %r8, %r11
    mov  %rbx, %r10
    inc  %r10
.Ldivloop:
    cmp  %r12, %r10
    jge  .Ldivdone
    lea  (%r11,%rbx,8), %rcx
    movsd (%rcx), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, (%rcx)
    add  %r8, %r11
    inc  %r10
    jmp  .Ldivloop
.Ldivdone:

.Lupdate:
    /* rank-1 update: A[i][j] -= A[i][k]*A[k][j] for i,j > k */
    mov  %r9, %r11
    add  %r8, %r11
    mov  %rbx, %r10
    inc  %r10
.Lupd_i:
    cmp  %r12, %r10
    jge  .Lupd_idone
    lea  (%r11,%rbx,8), %rcx
    movsd (%rcx), %xmm4         /* A[i][k] */

    lea  8(%r9,%rbx,8), %rsi    /* &A[k][k+1] */
    lea  8(%r11,%rbx,8), %rdi   /* &A[i][k+1] */
    mov  %rbx, %rdx
    inc  %rdx
.Lupd_j:
    cmp  %r12, %rdx
    jge  .Lupd_jdone
    movsd (%rsi), %xmm5         /* A[k][j] */
    mulsd %xmm4, %xmm5          /* A[i][k]*A[k][j] */
    movsd (%rdi), %xmm6         /* A[i][j] */
    subsd %xmm5, %xmm6
    movsd %xmm6, (%rdi)
    add  $8, %rsi
    add  $8, %rdi
    inc  %rdx
    jmp  .Lupd_j
.Lupd_jdone:
    add  %r8, %r11
    inc  %r10
    jmp  .Lupd_i
.Lupd_idone:

    inc  %rbx
    jmp  .Lkloop

.Ldone:
    mov  %r15, %rax
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
.size lu, .-lu
