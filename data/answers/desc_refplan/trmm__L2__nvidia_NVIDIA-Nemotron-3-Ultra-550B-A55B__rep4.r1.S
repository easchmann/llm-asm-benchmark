.section .text
.globl trmm
.type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    /* rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
    vbroadcastsd %xmm0, %ymm0          /* ymm0 = alpha broadcast */

    movq %rcx, %r14                    /* r14 = B base */
    movq %rsi, %r12
    andq $-4, %r12                     /* r12 = n & -4 (vector element limit) */

    xorq %r9, %r9                      /* r9 = i = 0 */
    movq %r14, %r8                     /* r8 = B + i*n*8 (row i pointer) */

    movq %rdi, %rbx
    salq $3, %rbx                      /* rbx = stride_A = 8*m */
    movq %rsi, %r13
    salq $3, %r13                      /* r13 = stride_B = 8*n */

.outer_loop:
    cmpq %rdi, %r9
    jge .done

    leaq 1(%r9), %r11                  /* r11 = k = i+1 */
    cmpq %rdi, %r11
    jge .scale_row                     /* no k > i */

    /* rax = &A[k][i] for k=i+1 */
    imulq %rdi, %r9, %rax              /* rax = i*m */
    addq %rdi, %rax                    /* rax = (i+1)*m */
    addq %r9, %rax                     /* rax = (i+1)*m + i */
    leaq (%rdx,%rax,8), %rax           /* rax = A + ((i+1)*m + i)*8 */

    /* r10 = &B[k][0] for k=i+1 */
    imulq %rsi, %r11, %r10             /* r10 = (i+1)*n */
    leaq (%r14,%r10,8), %r10           /* r10 = B + (i+1)*n*8 */

.inner_loop:
    /* Load A[k][i] and broadcast to ymm2 */
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2          /* ymm2 = A[k][i] broadcast */

    /* Vector loop: j = 0 .. r12-1 step 4 */
    xorq %rcx, %rcx                    /* rcx = j (element index) */
.vector_loop:
    cmpq %r12, %rcx
    jge .scalar_loop

    vmovupd (%r10,%rcx,8), %ymm3       /* load B[k][j:j+3] */
    vmulpd %ymm2, %ymm3, %ymm3         /* * A[k][i] */
    vmovupd (%r8,%rcx,8), %ymm4        /* load B[i][j:j+3] */
    vaddpd %ymm3, %ymm4, %ymm4         /* accumulate */
    vmovupd %ymm4, (%r8,%rcx,8)        /* store B[i][j:j+3] */

    addq $4, %rcx
    jmp .vector_loop

.scalar_loop:
    /* rcx == r12 here */
.scalar_loop_start:
    cmpq %rsi, %rcx
    jge .next_k

    vmovsd (%r10,%rcx,8), %xmm3        /* load B[k][j] */
    vmulsd %xmm2, %xmm3, %xmm3         /* * A[k][i] */
    vmovsd (%r8,%rcx,8), %xmm4         /* load B[i][j] */
    vaddsd %xmm3, %xmm4, %xmm4         /* accumulate */
    vmovsd %xmm4, (%r8,%rcx,8)         /* store B[i][j] */

    incq %rcx
    jmp .scalar_loop_start

.next_k:
    addq %rbx, %rax                    /* next A[k][i] */
    addq %r13, %r10                    /* next row of B */
    incq %r11                          /* k++ */
    cmpq %rdi, %r11
    jl .inner_loop

.scale_row:
    /* Scale row i by alpha */
    xorq %rcx, %rcx
.scale_vector:
    cmpq %r12, %rcx
    jge .scale_scalar

    vmovupd (%r8,%rcx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rcx,8)

    addq $4, %rcx
    jmp .scale_vector

.scale_scalar:
.scale_scalar_start:
    cmpq %rsi, %rcx
    jge .next_row

    vmovsd (%r8,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rcx,8)

    incq %rcx
    jmp .scale_scalar_start

.next_row:
    incq %r9                           /* i++ */
    addq %r13, %r8                     /* next row of B */
    jmp .outer_loop

.done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
