.globl mm2
mm2:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved/argument registers */
    movq %rdi, %r12          /* r12 = ni */
    movq %rsi, %r13          /* r13 = nj */
    movq %rdx, %r14          /* r14 = nk */
    movq %rcx, %r15          /* r15 = nl */
    
    /* alpha in xmm0, beta in xmm1 */
    /* tmp in r8, A in r9, B in (rsp+64), C in (rsp+72), D in (rsp+80) */
    movq %rsp, %rax
    addq $48, %rax /* sub after pushes */
    
    /* Actual Stack offsets:
       After 6 pushes (48 bytes), first arg is at rsp + 48 + 8 (ret) = rsp+56.
       7th arg (tmp): rsp+56
       8th arg (A):   rsp+64
       9th arg (B):   rsp+72
       10th arg (C):  rsp+80
       11th arg (D):  rsp+88
    */

    movq 56(%rsp), %rax      /* tmp */
    /* movq 64(%rsp), %r9 -> r9 is already A */
    
    /* Vector constants */
    vbroadcastsd %xmm0, %ymm10 /* alpha_vec = alpha */
    vbroadcastsd %xmm1, %ymm11 /* beta_vec -> later */


    /* Loop 1: Scale D by beta: D = beta * D */
    /* D: ni x nl */
    movq %r12, %rcx          /* counter i = ni */
    movq 88(%rsp), %rdi      /* ptr to D row */
    movq %r15, %rsi          /* nl */

    /* Broadcast beta */
    vbroadcastsd %xmm1, %ymm10

scale_d_row_loop:
    testq %rsi, %rsi
    jz .Lend_scale_d_row
    
    movq %rsi, %rdx          /* j = nl */
    movq %rdi, %rbx          /* ptr current element */
    
    /* Vector loop */
    movq %rdx, %r8
    shrq $2, %r8
    testq %r8, %r8
    jz .Lscale_d_scalar

scale_d_vec_loop:
    vmulpd (%rbx), %ymm10, %ymm0
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    decq %r8
    jnz scale_d_vec_loop

    andq $3, %rdx
.Lscale_d_scalar:
    testq %rdx, %rdx
    jz .Lend_scale_d_row

scale_d_scal_loop:
    vmulsd (%rbx), %xmm1, %xmm0
    vmovsd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rdx
    jnz scale_d_scal_loop

.Lend_scale_d_row:
    addq %rsi, %rsi
    addq %rsi, %rsi
    addq %rsi, %rsi            /* offset = nl * 8 */
    addq %rsi, %rdi
    decq %rcx
    jnz scale_d_row_loop


    /* Loop 2: tmp = alpha * (A * B) */
    /* tmp: ni x nj */
    /* Register usage:
       r12: i (ni)
       r13: j (nj)
       r14: k (nk)
       r15: nl (not used here)
       rax: tmp ptr
       rdi: A ptr
       rsi: B ptr
       r9: A base
       rdx: B base (load from stack)
       r8: tmp base
    
       Inner loop vectorizes over j (nj).
    */

    vbroadcastsd %xmm0, %ymm10 /* alpha_vec */
    
    movq 56(%rsp), %r8         /* tmp base */
    movq %r9, %rdi             /* A base */
    movq 72(%rsp), %rsi        /* B base */
    
    movq %r12, %rcx            /* i = ni */

.Li_loop: /* i loop */
    /* Check vectorization of j */
    movq %r13, %rax            /* j counter */
    movq %r8, %rbx             /* tmp write ptr */
    movq %rsi, %r11            /* B read ptr (restores for each k?) No, B is row major.
                                 tmp[i,j] = sum_k A[i,k]*B[k,j].
                                 B[k,j] stride 1.
                                 To vectorize over j (nj), we load B[k, j:j+3].
                                 
                                 Different approach for Tmp:
                                 Zero tmp row, then loop k:
                                 for k in 0..nk:
                                   a = alpha * A[i,k]
                                   for j: tmp[i,j] += a * B[k,j]
                                 
                                 This is row-based vectorizable.
                                 Memory access:
                                   A: stride 1 if k varies. But we want j vectorized.
                                   So A[i,k] is a broadcast scalar.
                                   B[k,j] is contig vector.
                                   tmp[i,j] is contig vector.
    */
    
    /* Zero tmp row i (r8) of length nj */
    vpxor %ymm0, %ymm0, %ymm0
    movq %r13, %rdx            /* len nj */
    movq %r8, %r10
.Lzero_tmp_vec:
    cmpq $4, %rdx
    jl .Lzero_tmp_scal
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    subq $4, %rdx
    jmp .Lzero_tmp_vec

.Lzero_tmp_scal:
    testq %rdx, %rdx
    jz .Lzero_tmp_done
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rdx
    jmp .Lzero_tmp_scal
.Lzero_tmp_done:

    /* Loop k (nk) */
    movq %rdi, %r9             /* A ptr (A[i, 0]) */
    movq %rsi, %r10            /* B ptr (B[0, 0]) */
    movq %r14, %r11            /* k counter */
    
.Lk_loop:
    /* Load a = alpha * A[i,k] */
    vmovsd (%r9), %xmm0
    vmulsd %xmm0, %xmm10, %xmm1
    vbroadcastsd %xmm1, %ymm0
    
    /* Vector j loop */
    movq %r8, %rbx             /* tmp ptr */
    movq %r10, %r12            /* B ptr */
    movq %r13, %rdx            /* j count */
    
.Lj_vec:
    cmpq $4, %rdx
    jl .Lj_scal
    vmovupd (%r12), %ymm2
    vmulpd %ymm2, %ymm0, %ymm3
    vaddpd (%rbx), %ymm3, %ymm4
    vmovupd %ymm4, (%rbx)
    
    addq $32, %rbx
    addq $32, %r12
    subq $4, %rdx
    jmp .Lj_vec

.Lj_scal:
    testq %rdx, %rdx
    jz .Lj_done
    vmovsd (%r12), %xmm2
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd (%rbx), %xmm3, %xmm4
    vmovsd %xmm4, (%rbx)
    
    addq $8, %rbx
    addq $8, %r12
    decq %rdx
    jmp .Lj_scal

.Lj_done:
    /* Advance A and B */
    addq $8, %r9               /* A[i, k+1] */
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r10            /* B[k+1, 0] = B[k,0] + nj*8 */
    
    decq %r11
    jnz .Lk_loop
    
    /* Advance A ptr to next row (A is nxnk) */
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %rdi
    
    /* Advance B ptr */
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %rsi
    
    /* Advance tmp ptr */
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8
    
    decq %rcx
    jnz .Li_loop


    /* Loop 3: D += beta? No, D += tmp * C */
    /* D[i, l] += sum_j tmp[i,j] * C[j,l] */
    /* 
       Optimize vectorization over l (nl).
       tmp[i,j] is scalar.
       C[j, l] is vector over l.
       D[i, l] is vector over l.
       
       Structure:
       Loop i:
         Loop j:
           val = tmp[i,j]
           Broadcast val
           Loop l (vector):
             D[i,l] += val * C[j,l]
    */
    
    movq 56(%rsp), %r8         /* tmp */
    movq 88(%rsp), %r12        /* D */
    
    movq 80(%rsp), %r9         /* C base */
    
    /* Registers:
       r12: D ptr
       r8:  tmp ptr
       r13: nj
       r15: nl
       r14: nk (not used)
    */

    /* Loop i (ni) */
    /* We need outer i loop. Save ni to stack or reg. use r11 (callee saved? No.
       Need a register for ni. use %rbx. */
    movq %r12, %rbx /* Save ni in rbx */
    
    movq %r12, %rcx /* D ptr */
    
.Li3_loop:
    /* Loop j (nj) */
    movq %r13, %rdx            /* j counter */
    movq %r8, %r10             /* tmp ptr */
    movq %r9, %r11             /* C ptr (loop over rows of C) */
    
.Lj3_loop:
    vmovsd (%r10), %xmm0
    vbroadcastsd %xmm0, %ymm1
    
    /* Vector l loop */
    movq %rcx, %rax            /* D ptr */
    movq %r11, %rsi            /* C ptr */
    movq %r15, %r12            /* l counter */
    
.Ll3_vec:
    cmpq $4, %r12
    jl .Ll3_scal
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd (%rax), %ymm3, %ymm2
    vmovupd %ymm2, (%rax)
    
    addq $32, %rax
    addq $32, %rsi
    subq $4, %r12
    jmp .Ll3_vec

.Ll3_scal:
    testq %r12, %r12
    jz .Ll3_done
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm0, %xmm3
    vaddsd (%rax), %xmm3, %xmm2
    vmovsd %xmm2, (%rax)
    
    addq $8, %rax
    addq $8, %rsi
    decq %r12
    jmp .Ll3_scal

.Ll3_done:
    addq $8, %r10              /* tmp[i, j+1] */
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %r11            /* C[j+1, 0] */
    
    decq %rdx
    jnz .Lj3_loop
    
    /* Advance D */
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %rcx
    
    /* Advance tmp */
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8
    
    /* Restore r12 from rbx (ni) counter? No, rbx is loop counter.
       Wait, rbx was "ni counter". Let's decrement rbx.
    */
    decq %rbx
    jnz .Li3_loop
    
.Lend:
    vzeroupper

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    
    ret
