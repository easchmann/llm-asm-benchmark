/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Computes: D = alpha * A * B * C + beta * D
 *   A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (all row-major)
 *
 * Algorithm (row-wise, SIMD friendly):
 *   Pass 1: tmp[i][:] = alpha * A[i][:] * B        (tmp row used as accumulator)
 *   Pass 2: D[i][:]   = beta * D[i][:] + tmp[i][:] * C
 *
 * Registers:
 *   rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r9=A r10=B r11=C rbx=D
 *   rax,rbp,r13,r14,r15 scratch   r12=i   ymm0=alpha ymm1=beta ymm2=0
 */

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* stack args: at entry B=[rsp+8] C=[rsp+16] D=[rsp+24]; rsp is now 48 lower */
    mov 56(%rsp), %r10          /* r10 = B */
    mov 64(%rsp), %r11          /* r11 = C */
    mov 72(%rsp), %rbx          /* rbx = D */

    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha (every lane) */
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = beta  (every lane) */
    vxorpd %ymm2, %ymm2, %ymm2  /* ymm2 = 0.0 */

    xor %r12d, %r12d            /* i = 0 */
.Li_loop:
    cmp %rdi, %r12
    jae .Ldone

    /* row bases for this i */
    mov %r12, %rax
    imul %rdx, %rax             /* i*nk */
    lea (%r9,%rax,8), %r14      /* r14 = A row i */
    mov %r12, %rax
    imul %rsi, %rax             /* i*nj */
    lea (%r8,%rax,8), %r15      /* r15 = tmp row i */

    /* ---------- pass 1: tmp row i = alpha * A row i * B ---------- */

    /* zero tmp row i */
    mov %r15, %rbp
    mov %rsi, %rax              /* rax = nj */
.Lz_vec:
    cmp $4, %rax
    jl .Lz_tail
    vmovupd %ymm2, (%rbp)
    add $32, %rbp
    sub $4, %rax
    jmp .Lz_vec
.Lz_tail:
    test %rax, %rax
    jz .Lz_done
.Lz_s:
    vmovsd %xmm2, (%rbp)
    add $8, %rbp
    dec %rax
    jnz .Lz_s
.Lz_done:

    xor %r13d, %r13d            /* k = 0 */
.Lk_loop:
    cmp %rdx, %r13
    jae .Lk_done

    /* a = alpha * A[i][k], broadcast */
    vmulsd (%r14,%r13,8), %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* rbp = B row k */
    mov %r13, %rax
    imul %rsi, %rax
    lea (%r10,%rax,8), %rbp

    /* restart r15 at tmp row i (inner loop walks it forward) */
    mov %r12, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r15

    mov %rsi, %rax              /* rax = nj */
.Lp1_vec:
    cmp $4, %rax
    jl .Lp1_tail
    vmovupd (%r15), %ymm4
    vfmadd231pd (%rbp), %ymm3, %ymm4   /* tmp += a * B */
    vmovupd %ymm4, (%r15)
    add $32, %rbp
    add $32, %r15
    sub $4, %rax
    jmp .Lp1_vec
.Lp1_tail:
    test %rax, %rax
    jz .Lp1_done
.Lp1_s:
    vmulsd (%rbp), %xmm3, %xmm4        /* a * B[k][j] */
    vaddsd (%r15), %xmm4, %xmm4        /* + tmp[i][j] */
    vmovsd %xmm4, (%r15)
    add $8, %rbp
    add $8, %r15
    dec %rax
    jnz .Lp1_s
.Lp1_done:
    inc %r13
    jmp .Lk_loop
.Lk_done:

    /* ---------- pass 2: D row i = beta*D row i + tmp row i * C ---------- */
    mov %r12, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r15      /* r15 = tmp row i (kept, indexed) */
    mov %r12, %rax
    imul %rcx, %rax
    lea (%rbx,%rax,8), %r14     /* r14 = D row i */

    /* scale D row by beta */
    mov %rcx, %rax              /* rax = nl */
.Ls_vec:
    cmp $4, %rax
    jl .Ls_tail
    vmulpd (%r14), %ymm1, %ymm4
    vmovupd %ymm4, (%r14)
    add $32, %r14
    sub $4, %rax
    jmp .Ls_vec
.Ls_tail:
    test %rax, %rax
    jz .Ls_done
.Ls_s:
    vmulsd (%r14), %xmm1, %xmm4
    vmovsd %xmm4, (%r14)
    add $8, %r14
    dec %rax
    jnz .Ls_s
.Ls_done:

    xor %r13d, %r13d            /* t = 0 */
.Lj2_loop:
    cmp %rsi, %r13
    jae .Lj2_done

    /* ymm3 = tmp[i][t], all lanes */
    vbroadcastsd (%r15,%r13,8), %ymm3

    /* rbp = C row t */
    mov %r13, %rax
    imul %rcx, %rax
    lea (%r11,%rax,8), %rbp

    /* r14 = D row i (restart) */
    mov %r12, %rax
    imul %rcx, %rax
    lea (%rbx,%rax,8), %r14

    mov %rcx, %rax              /* rax = nl */
.Lp2_vec:
    cmp $4, %rax
    jl .Lp2_tail
    vmovupd (%r14), %ymm4
    vfmadd231pd (%rbp), %ymm3, %ymm4   /* D += t * C */
    vmovupd %ymm4, (%r14)
    add $32, %rbp
    add $32, %r14
    sub $4, %rax
    jmp .Lp2_vec
.Lp2_tail:
    test %rax, %rax
    jz .Lp2_done
.Lp2_s:
    vmulsd (%rbp), %xmm3, %xmm4        /* t * C[t][j] */
    vaddsd (%r14), %xmm4, %xmm4        /* + D[i][j] */
    vmovsd %xmm4, (%r14)
    add $8, %rbp
    add $8, %r14
    dec %rax
    jnz .Lp2_s
.Lp2_done:
    inc %r13
    jmp .Lj2_loop
.Lj2_done:

    inc %r12
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
