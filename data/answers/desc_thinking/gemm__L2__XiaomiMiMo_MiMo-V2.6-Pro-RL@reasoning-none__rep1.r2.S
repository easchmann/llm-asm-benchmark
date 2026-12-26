/* gemm assembly implementation: C = alpha * A * B + beta * C */
/* System V ABI: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B */

.globl gemm
.type gemm, @function
.text

gemm:
    /* Prologue */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Setup */
    mov %rdi, %r12        /* r12 = ni */
    mov %rsi, %r13        /* r13 = nj */
    mov %rdx, %r14        /* r14 = nk */
    mov %rcx, %r15        /* r15 = C */
    mov %r8,  %rbx        /* rbx = A */
    mov %r9,  %r8         /* r8 = B (overwrite r9) */
    
    vbroadcastsd %xmm0, %ymm15    /* ymm15 = alpha */
    vbroadcastsd %xmm1, %ymm14    /* ymm14 = beta */
    
    /* Calculate Strides */
    mov %r13, %rax
    shl $3, %rax
    push %rax             /* push nj*8 (stride B and C) */
    
    mov %r14, %rax
    shl $3, %rax
    push %rax             /* push nk*8 (stride A) */
    
    /* Stack: [rsp]=stride_A, [rsp+8]=stride_B */

.Louter_i:
    /* Check if we have 4 rows of A */
    cmp $4, %r12
    jl .Ltail_i
    
    /* Loop over J in blocks of 4 */
    mov %r15, %rax        /* rax = C current row 0 */
    
.Louter_j:
    /* Check if we have 4 columns of B */
    cmp $4, %r13
    jl .Ltail_j
    
    /* Accumulators: 4 rows x 4 cols */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    
    /* Pointers for A rows (r15 is C, rax is C block, rbx is A row 0) */
    mov %rbx, %rdx        /* rdx = A[0,k] */
    mov (%rsp), %r9       /* stride_A */
    lea (%rdx, %r9), %r10   /* r10 = A[1,k] */
    lea (%r10, %r9), %r11   /* r11 = A[2,k] */
    lea (%r11, %r9), %r9    /* r9  = A[3,k] */
    
    /* B pointer */
    mov %r8, %rdi         /* rdi = B[k0, j0] */
    
    /* K counter */
    mov %r14, %rsi
    
.Lmain_k:
    /* Load B[k, j..j+3] */
    vmovapd (%rdi), %ymm8
    vmovapd 32(%rdi), %ymm9
    
    /* Broadcast A[n, k] */
    vbroadcastsd (%rdx), %ymm12
    vbroadcastsd (%r10), %ymm10
    vbroadcastsd (%r11), %ymm11
    vbroadcastsd (%r9),  %ymm13
    
    /* Acc[n] += A[n,k] * B[k, j..j+3] */
    vfmadd231pd %ymm8, %ymm12, %ymm0
    vfmadd231pd %ymm8, %ymm10, %ymm1
    vfmadd231pd %ymm8, %ymm11, %ymm2
    vfmadd231pd %ymm8, %ymm13, %ymm3
    
    /* Advance pointers for next k */
    mov (%rsp), %rcx      /* stride_A = nk*8 */
    add %rcx, %rdx
    add %rcx, %r10
    add %rcx, %r11
    add %rcx, %r9
    
    /* B pointer moves by stride_B (nj*8) */
    mov 8(%rsp), %rcx
    add %rcx, %rdi
    
    dec %rsi
    jg .Lmain_k
    
    /* Update C with results */
    /* rax is C block ptr. We need ymm blocks */
    
    /* --- Row 0 --- */
    vmovapd (%rax), %ymm8
    vmovapd 32(%rax), %ymm9
    vmulpd %ymm15, %ymm0, %ymm0
    vmulpd %ymm15, %ymm1, %ymm1
    vfmadd231pd %ymm14, %ymm8, %ymm0
    vfmadd231pd %ymm14, %ymm9, %ymm1
    vmovapd %ymm0, (%rax)
    vmovapd %ymm1, 32(%rax)
    
    /* --- Row 1 --- */
    mov (%rsp), %rcx /* Wait, stride_B is 8(%rsp) */
    mov 8(%rsp), %r9
    lea (%rax, %r9), %r10 /* C Row 1 */
    vmovapd (%r10), %ymm8
    vmovapd 32(%r10), %ymm9
    vmulpd %ymm15, %ymm2, %ymm2
    vmulpd %ymm15, %ymm3, %ymm3
    vfmadd231pd %ymm14, %ymm8, %ymm2
    vfmadd231pd %ymm14, %ymm9, %ymm3
    vmovapd %ymm2, (%r10)
    vmovapd %ymm3, 32(%r10)
    
    /* ... This is getting complex because we only have 4 accumulators. */
    /* Let's simplify to 4x1 blocking. It's much easier and faster to write. */
    jmp .Loop_4x1
    
.Loop_4x1:
    /* Reset C pointer */
    mov %r15, %rax
    
    /* J counter */
    mov %r13, %r10
.Loop_J_proc:
    /* Accumulators for 4 rows, 1 col (scalar) */
    vxorpd %ymm0, %ymm0, %ymm0
    
    /* A pointers for 4 rows */
    mov %rbx, %rdx
    mov (%rsp), %r9
    lea (%rdx, %r9), %r10
    lea (%r10, %r9), %r11
    lea (%r11, %r9), %r9
    
    /* B pointer */
    mov %r8, %rdi
    
    /* K counter */
    mov %r14, %rsi
.Loop_K_proc:
    /* Load B[k, j] */
    vmovsd (%rdi), %ymm8
    
    /* Broadcast A */
    vbroadcastsd (%rdx), %ymm12
    vbroadcastsd (%r10), %ymm10
    vbroadcastsd (%r11), %ymm11
    vbroadcastsd (%r9),  %ymm13
    
    /* Acc += A*B */
    vfmadd231pd %ymm8, %ymm12, %ymm0
    
    /* Advance */
    mov (%rsp), %rcx
    add %rcx, %rdx
    add %rcx, %r10
    add %rcx, %r11
    add %rcx, %r9
    
    mov 8(%rsp), %rcx
    add %rcx, %rdi
    
    dec %rsi
    jg .Loop_K_proc
    
    /* Update C */
    vmovsd (%rax), %ymm8
    vmulpd %ymm15, %ymm0, %ymm0
    vfmadd231pd %ymm14, %ymm8, %ymm0
    vmovsd %ymm0, (%rax)
    
    /* Advance C and B (next j) */
    add $8, %rax
    add $8, %r8
    
    dec %r10
    jg .Loop_J_proc
    
    /* End of i block */
    /* A += 4 * stride_A */
    mov (%rsp), %rcx
    lea (%rbx, %rcx, 4), %rbx
    /* C += 4 * stride_B */
    mov 8(%rsp), %rcx
    lea (%r15, %rcx, 4), %r15
    
    sub $4, %r12
    jg .Loop_4x1
    
    jmp .Lepilogue
