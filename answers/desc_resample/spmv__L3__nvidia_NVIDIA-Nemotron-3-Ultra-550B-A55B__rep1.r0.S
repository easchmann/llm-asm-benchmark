.text
.globl spmv
.type spmv, @function
spmv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %rbx        /* nrows */
    movq    %rdx, %r12        /* rowptr */
    movq    %rcx, %r13        /* col */
    movq    %r8,  %r14        /* val */
    movq    %r9,  %r15        /* x */
    /* y is the 7th argument, on stack at 8(%rsp) before pushes.
       After 5 pushes (40 bytes), y is at 48(%rsp) */
    movq    48(%rsp), %r11    /* y */

    xorq    %r10, %r10        /* row index i = 0 */

.Louter_loop:
    cmpq    %rbx, %r10
    jge     .Ldone

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r12,%r10,8), %rax       /* start = rowptr[i] */
    movq    8(%r12,%r10,8), %rcx      /* end   = rowptr[i+1] */

    xorpd   %xmm0, %xmm0              /* sum = 0.0 */

    cmpq    %rcx, %rax
    jge     .Lstore_y                 /* empty row */

.Linner_loop:
    /* Load column index */
    movq    (%r13,%rax,8), %rdx       /* col[k] */
    /* Load val[k] */
    movsd   (%r14,%rax,8), %xmm1
    /* Load x[col[k]] */
    movsd   (%r15,%rdx,8), %xmm2
    /* Multiply and accumulate */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %rcx, %rax
    jl      .Linner_loop

.Lstore_y:
    movsd   %xmm0, (%r11,%r10,8)      /* y[i] = sum */
    incq    %r10
    jmp     .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
