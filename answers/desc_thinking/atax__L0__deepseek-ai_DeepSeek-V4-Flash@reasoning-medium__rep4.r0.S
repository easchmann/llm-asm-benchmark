/* atax implementation in x86-64 assembly (AT&T syntax) */

.text
.globl atax
.type atax, @function

atax:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq %rdi, %r12        /* m */
    movq %rsi, %r13        /* n */
    movq %rdx, %r14        /* A */
    movq %rcx, %r15        /* x */
    movq %r8, %rbx         /* y */
    movq %r9, %rbp         /* tmp */

    /* ---- Zero y ---- */
    vxorps %ymm0, %ymm0, %ymm0
    xorl %eax, %eax        /* j = 0 */

.Lzero_y_loop:
    leaq 4(%rax), %rdx     /* j + 4 */
    cmpq %r13, %rdx
    jg .Lzero_y_tail       /* if j+4 > n, go to tail */
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Lzero_y_loop

.Lzero_y_tail:
    cmpq %rax, %r13
    jle .Lzero_y_done
    vmovsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lzero_y_tail
.Lzero_y_done:

    /* ---- Main loop over i ---- */
    xorl %r10d, %r10d      /* i = 0 */

.Li_loop:
    cmpq %r12, %r10
    jge .Ldone

    /* Compute A[i*n] address into r11 */
    movq %r10, %rax
    imulq %r13, %rax       /* i*n */
    leaq (%r14,%rax,8), %r11  /* r11 = &A[i*n] */

    /* ---- Dot product: compute tmp[i] = sum_j A[i*n+j] * x[j] ---- */
    vxorps %ymm1, %ymm1, %ymm1   /* vector accumulator = 0 */
    xorl %eax, %eax        /* j = 0 */

.Ldot_loop:
    leaq 4(%rax), %rdx
    cmpq %r13, %rdx
    jg .Ldot_tail
    vmovupd (%r11,%rax,8), %ymm2   /* A[i*n+j .. +3] */
    vmovupd (%r15,%rax,8), %ymm3   /* x[j .. +3] */
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    jmp .Ldot_loop

.Ldot_tail:
    vxorps %xmm0, %xmm0, %xmm0     /* scalar tail sum = 0 */
.Ldot_tail_loop:
    cmpq %rax, %r13
    jle .Ldot_tail_done
    vmovsd (%r11,%rax,8), %xmm2
    vmulsd (%r15,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rax
    jmp .Ldot_tail_loop
.Ldot_tail_done:

    /* Horizontal reduction of ymm1 */
    vextractf128 $1, %ymm1, %xmm2  /* high 128 bits */
    vaddpd %xmm2, %xmm1, %xmm1     /* low + high */
    vhaddpd %xmm1, %xmm1, %xmm1    /* sum = xmm1[0]+xmm1[1] in both lanes */
    vaddsd %xmm0, %xmm1, %xmm1     /* total sum = vector sum + tail sum */

    /* Store tmp[i] */
    vmovsd %xmm1, (%rbp,%r10,8)

    /* ---- Update y: y[j] += A[i*n+j] * tmp[i] ---- */
    vbroadcastsd %xmm1, %ymm0      /* ymm0 = [tmp[i], tmp[i], tmp[i], tmp[i]] */
    xorl %eax, %eax        /* j = 0 */

.Ly_update_loop:
    leaq 4(%rax), %rdx
    cmpq %r13, %rdx
    jg .Ly_update_tail
    vmovupd (%rbx,%rax,8), %ymm2   /* load y[j..+3] */
    vmovupd (%r11,%rax,8), %ymm3   /* load A[i*n+j..+3] */
    vmulpd %ymm0, %ymm3, %ymm4     /* A * tmp[i] */
    vaddpd %ymm4, %ymm2, %ymm2     /* y += A*tmp */
    vmovupd %ymm2, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Ly_update_loop

.Ly_update_tail:
    cmpq %rax, %r13
    jle .Ly_update_done
    vmovsd (%rbx,%rax,8), %xmm2    /* y[j] */
    vmovsd (%r11,%rax,8), %xmm3    /* A[i*n+j] */
    vmulsd %xmm1, %xmm3, %xmm3     /* A * tmp[i] */
    vaddsd %xmm3, %xmm2, %xmm2     /* y += A*tmp */
    vmovsd %xmm2, (%rbx,%rax,8)
    incq %rax
    jmp .Ly_update_tail
.Ly_update_done:

    /* Next i */
    incq %r10
    jmp .Li_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
