/* scal: multiply each element of x by a */
.text
.globl scal
.type scal, @function

scal:
    /* Store scalar a on stack to broadcast into ymm register */
    subq $8, %rsp               /* allocate 8 bytes, keep stack aligned */
    vmovsd %xmm0, (%rsp)        /* store a */
    vbroadcastsd (%rsp), %ymm1  /* ymm1 = {a, a, a, a} */
    addq $8, %rsp

    /* rdi = n, rsi = x */
    xorl %ecx, %ecx             /* index = 0 */

    /* vector_count = n / 4 */
    movq %rdi, %r8
    shrq $2, %r8
    testq %r8, %r8
    jz .L_skip_loop

.L_vec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2   /* load 4 doubles */
    vmulpd %ymm1, %ymm2, %ymm2      /* scale by a */
    vmovupd %ymm2, (%rsi,%rcx,8)    /* store back */
    addq $4, %rcx
    decq %r8
    jnz .L_vec_loop

.L_skip_loop:
    /* remaining = n - processed_count */
    movq %rdi, %rax
    subq %rcx, %rax
    jle .L_done          /* nothing left */

.L_rem_loop:
    vmovsd (%rsi,%rcx,8), %xmm2   /* load one double */
    vmulsd %xmm0, %xmm2, %xmm2    /* multiply by a */
    vmovsd %xmm2, (%rsi,%rcx,8)   /* store */
    incq %rcx
    decq %rax
    jnz .L_rem_loop

.L_done:
    ret

.size scal, .-scal
