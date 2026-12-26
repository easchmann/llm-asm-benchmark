    .text
    .globl histogram
    .type histogram, @function

/* Zero a region: %rdi = pointer, %rcx = number of qwords. Clobbers %rdi,%rcx,%xmm0 */
.macro ZEROQ
    pxor  %xmm0, %xmm0
    cmp   $8, %rcx
    jb    2f
1:
    movups %xmm0, (%rdi)
    movups %xmm0, 16(%rdi)
    movups %xmm0, 32(%rdi)
    movups %xmm0, 48(%rdi)
    add   $64, %rdi
    sub   $8, %rcx
    cmp   $8, %rcx
    jae   1b
2:
    test  %rcx, %rcx
    jz    3f
4:
    movq  $0, (%rdi)
    add   $8, %rdi
    dec   %rcx
    jnz   4b
3:
.endm

histogram:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    mov   %rdi, %r8          /* n     */
    mov   %rsi, %r9          /* data  */
    mov   %rdx, %rbx         /* nbins */
    mov   %rcx, %r11         /* hist  */

    /* ---- hist[0..nbins) = 0 ---- */
    mov   %r11, %rdi
    mov   %rbx, %rcx
    ZEROQ

    /* Use 4 private histograms (hist + 3 on the stack) when the bin
       array is small enough and there is enough work to pay for it.
       This breaks the store->load dependency chain that otherwise
       serializes repeated updates of the same bin.                 */
    cmp   $1024, %rbx
    ja    .Lsimple
    cmp   $64, %r8
    jb    .Lsimple

    /* sz = roundup(nbins*8, 16) ; allocate 3*sz bytes of scratch */
    lea   15(,%rbx,8), %rax
    and   $-16, %rax
    mov   %rax, %r15               /* sz    */
    lea   (%rax,%rax,2), %r10      /* 3*sz  */
    sub   %r10, %rsp
    and   $-16, %rsp
    mov   %rsp, %r12               /* h1 */
    lea   (%r12,%r15), %r13        /* h2 */
    lea   (%r13,%r15), %r14        /* h3 */

    mov   %r12, %rdi
    mov   %r10, %rcx
    shr   $3, %rcx                 /* qwords */
    ZEROQ

    mov   %r8, %r10                /* remaining elements */

.Lm_loop:
    cmp   $8, %r10
    jb    .Lm_rest
    mov   (%r9), %rax
    mov   8(%r9), %rcx
    mov   16(%r9), %rsi
    mov   24(%r9), %rdi
    incq  (%r11,%rax,8)
    incq  (%r12,%rcx,8)
    incq  (%r13,%rsi,8)
    incq  (%r14,%rdi,8)
    mov   32(%r9), %rax
    mov   40(%r9), %rcx
    mov   48(%r9), %rsi
    mov   56(%r9), %rdi
    incq  (%r11,%rax,8)
    incq  (%r12,%rcx,8)
    incq  (%r13,%rsi,8)
    incq  (%r14,%rdi,8)
    add   $64, %r9
    sub   $8, %r10
    jmp   .Lm_loop

.Lm_rest:
    test  %r10, %r10
    jz    .Lmerge
.Lm_rest1:
    mov   (%r9), %rax
    incq  (%r11,%rax,8)
    add   $8, %r9
    dec   %r10
    jnz   .Lm_rest1

    /* ---- hist += h1 + h2 + h3 ---- */
.Lmerge:
    xor   %eax, %eax               /* i */
    mov   %rbx, %rcx
    shr   $1, %rcx                 /* number of 2-bin groups */
    jz    .Lmerge_tail
.Lmerge2:
    movdqu (%r11,%rax,8), %xmm0
    movdqu (%r12,%rax,8), %xmm1
    movdqu (%r13,%rax,8), %xmm2
    movdqu (%r14,%rax,8), %xmm3
    paddq  %xmm1, %xmm0
    paddq  %xmm3, %xmm2
    paddq  %xmm2, %xmm0
    movdqu %xmm0, (%r11,%rax,8)
    add   $2, %rax
    dec   %rcx
    jnz   .Lmerge2
.Lmerge_tail:
    cmp   %rbx, %rax
    jae   .Ldone
    mov   (%r12,%rax,8), %rdx
    add   (%r13,%rax,8), %rdx
    add   (%r14,%rax,8), %rdx
    add   %rdx, (%r11,%rax,8)
    jmp   .Ldone

    /* ---- plain single-histogram version ---- */
.Lsimple:
    mov   %r8, %r10
.Ls_loop:
    cmp   $4, %r10
    jb    .Ls_rest
    mov   (%r9), %rax
    mov   8(%r9), %rcx
    mov   16(%r9), %rsi
    mov   24(%r9), %rdi
    incq  (%r11,%rax,8)
    incq  (%r11,%rcx,8)
    incq  (%r11,%rsi,8)
    incq  (%r11,%rdi,8)
    add   $32, %r9
    sub   $4, %r10
    jmp   .Ls_loop
.Ls_rest:
    test  %r10, %r10
    jz    .Ldone
.Ls_rest1:
    mov   (%r9), %rax
    incq  (%r11,%rax,8)
    add   $8, %r9
    dec   %r10
    jnz   .Ls_rest1

.Ldone:
    lea   -40(%rbp), %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
