/* atax.S — AT&T syntax, x86-64, AVX2, System V */
.globl atax

.section .text
atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          /* m */
    movq %rsi, %rbx          /* n */
    movq %rdx, %r13          /* A base */
    movq %rcx, %rax          /* x base (caller-saved but we keep in r11 later) */
    movq %r8, %r14           /* y base */
    movq %r9, %r15           /* tmp base */
    movq %rax, %r11          /* keep x in r11 */

    /* ---- zero y[0..n-1] ---- */
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx          /* j = 0 */

    /* vector loop: j+=4 while j+4 <= n */
    movq %rbx, %rsi
    shrq $2, %rsi            /* n/4 */
    testq %rsi, %rsi
    jz  .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r14,%rcx,8)
    addq $4, %rcx
    decq %rsi
    jnz .Lzero_vec

.Lzero_tail:
    cmpq %rcx, %rbx
    jle .Lzero_done
.Lzero_scalar:
    movsd %xmm0, (%r14,%rcx,8)
    incq %rcx
    cmpq %rcx, %rbx
    jg .Lzero_scalar
.Lzero_done:

    /* ---- main i loop ---- */
    xorq %rdi, %rdi          /* i = 0 */
    movq %r13, %rsi          /* row_ptr = A */
    movq %rbx, %rax
    shlq $3, %rax            /* n*8 bytes per row */

.Louter:
    cmpq %r12, %rdi
    jge .Lend

    /* 1) compute tmp[i] = sum A[i*n+j]*x[j] */
    vxorpd %ymm1, %ymm1, %ymm1   /* acc vector */
    xorq %rcx, %rcx              /* j = 0 */

    /* vector inner */
    movq %rbx, %rdx
    shrq $2, %rdx                /* n/4 */
    testq %rdx, %rdx
    jz .Ldot_tail

.Ldot_vec:
    vmovupd (%rsi,%rcx,8), %ymm2   /* A row[j..j+3] */
    vmovupd (%r11,%rcx,8), %ymm3   /* x[j..j+3] */
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq $4, %rcx
    decq %rdx
    jnz .Ldot_vec

.Ldot_tail:
    cmpq %rcx, %rbx
    jge .Ldot_scalar_done
    /* should not happen (rcx <= n), but guard */
    jmp .Ldot_scalar_done

.Ldot_scalar_loop:
    movsd (%rsi,%rcx,8), %xmm2
    movsd (%r11,%rcx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq %rcx
.Ldot_scalar_done:
    cmpq %rcx, %rbx
    jg .Ldot_scalar_loop

    /* horizontal reduce ymm1 -> xmm1[0] */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    /* now xmm1[0] = tmp[i] */
    movsd %xmm1, (%r15,%rdi,8)     /* store tmp[i] */

    /* 2) y[j] += A[i*n+j] * tmp[i] */
    vbroadcastsd %xmm1, %ymm4       /* bcast tmp[i] */
    xorq %rcx, %rcx                /* j = 0 */

    /* vector update */
    movq %rbx, %rdx
    shrq $2, %rdx
    testq %rdx, %rdx
    jz .Lupdate_tail

.Lupdate_vec:
    vmovupd (%rsi,%rcx,8), %ymm2   /* A row block */
    vmovupd (%r14,%rcx,8), %ymm1   /* y current */
    vfmadd231pd %ymm2, %ymm4, %ymm1 /* y += A*tmp[i] */
    vmovupd %ymm1, (%r14,%rcx,8)
    addq $4, %rcx
    decq %rdx
    jnz .Lupdate_vec

.Lupdate_tail:
    cmpq %rcx, %rbx
    jg .Lupdate_scalar_loop
    jmp .Lupdate_done

.Lupdate_scalar_loop:
    movsd (%rsi,%rcx,8), %xmm2      /* A[i*n+j] */
    mulsd %xmm1, %xmm2              /* * tmp[i] (xmm1 low) */
    addsd (%r14,%rcx,8), %xmm2      /* + y[j] */
    movsd %xmm2, (%r14,%rcx,8)
    incq %rcx
    cmpq %rcx, %rbx
    jg .Lupdate_scalar_loop

.Lupdate_done:
    /* advance row_ptr and i */
    addq %rax, %rsi                /* row_ptr += n*8 */
    incq %rdi
    jmp .Louter

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
