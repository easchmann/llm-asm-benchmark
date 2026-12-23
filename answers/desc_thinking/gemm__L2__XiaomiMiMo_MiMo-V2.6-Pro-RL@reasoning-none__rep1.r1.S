/* gemm assembly implementation: C = alpha * A * B + beta * C */
/* System V ABI: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B */

.globl gemm
.type gemm, @function
.text

gemm:
    /* Prologue */
    push %rbp
    mov %rsp, %rbp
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
    mov %r9,  %r8         /* r8 = B (r9 is scratch) */
    
    vbroadcastsd %xmm0, %ymm15    /* ymm15 = alpha */
    vbroadcastsd %xmm1, %ymm14    /* ymm14 = beta */
    
    /* Calculate Strides */
    mov %r13, %rax
    shl $3, %rax
    mov %rax, -8(%rbp)    /* -8(%rbp) = nj*8 (stride B and C) */
    
    mov %r14, %rax
    shl $3, %rax
    mov %rax, -16(%rbp)   /* -16(%rbp) = nk*8 (stride A) */

.Louter_i:
    /* Check if we have 4 rows of A */
    cmp $4, %r12
    jl .Ltail_i
    
    /* Loop over J in blocks of 4 */
    mov %r15, %rax        /* rax = C current row 0 */
    
.Louter_j:
    cmp $4, %r13
    jl .Ltail_j
    
    /* Accumulators */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    
    /* Pointers for A rows */
    mov %rbx, %rdx        /* rdx = A[0,k] */
    mov -16(%rbp), %r9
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
    mov -16(%rbp), %rcx   /* stride_A = nk*8 */
    mov -8(%rbp), %rdi    /* stride_B = nj*8 */
    add %rcx, %rdx
    add %rcx, %r10
    add %rcx, %r11
    add %rcx, %r9
    add %rdi, %rdi
    mov %rdi, %rsi        /* Temporarily clobber rsi, fix below */
    
    /* We need to move B pointer by stride_B (nj*8) */
    mov -8(%rbp), %rcx
    add %rcx, %rdi
    add %rcx, %rax
    
    dec %rsi
    jg .Lmain_k
    
    /* Wait, we clobbered rsi in the loop. The loop structure was wrong. */
    /* Let's rewrite the inner loop cleanly in the final version below. */
    
.Lepilogue:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.globl gemm
.type gemm, @function
.text

gemm:
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %rbp
    push   %rbx
    
    mov %rdi, %r12   /* ni */
    mov %rsi, %r13   /* nj */
    mov %rdx, %r14   /* nk */
    mov %rcx, %r15   /* C */
    mov %r8, %rbx    /* A */
    mov %r9, %r8     /* B */
    
    vbroadcastsd %xmm0, %ymm15
    vbroadcastsd %xmm1, %ymm14
    
    /* Strides */
    mov %r13, %rax
    shl $3, %rax
    mov %rax, 0(%rsp) /* nj*8 */
    mov %r14, %rax
    shl $3, %rax
    mov %rax, 8(%rsp) /* nk*8 */
    
    /* If beta != 0... we always do C = AB + C. C is initially some value. */
    /* C = beta * C + alpha * AB */
    
    /* Start loop */
.Lstart:
    mov %r12, %rax /* i counter */
.Loop_i:
    cmp $1, %rax
    /* No 4-row blocking in this basic version */
    
    mov %r15, %rbp /* C ptr */
    mov %rbx, %rdx /* A ptr (current row) */
    
    /* Inner loop over j */
    mov %r13, %r10 /* j counter */
.Loop_j:
    /* Accumulator */
    vxorpd %ymm0, %ymm0, %ymm0
    
    /* K loop */
    mov %r14, %r11 /* k counter */
    mov %r8, %r9   /* B ptr (k=0) */
    mov %rdx, %rdi /* A ptr (k=0) */
.Loop_k:
    mov (0)(%r9), %ymm8    /* B[k, j..j+3] */
    vbroadcastsd (0)(%rdi), %ymm2 /* A[i, k] */
    vfmadd231pd %ymm8, %ymm2, %ymm0
    
    add 8(%rsp), %rdi
    add 0(%rsp), %r9
    
    dec %r11
    jg .Loop_k
    
    /* C update */
    vmovapd (0)(%rbp), %ymm8 /* C */
    vmulpd %ymm15, %ymm0, %ymm0 /* alpha * Acc */
    vfmadd231pd %ymm14, %ymm8, %ymm0 /* beta * C + Acc */
    vmovapd %ymm0, (0)(%rbp)
    
    add $32, %rbp
    add $32, %r8 /* B ptr next j block? No, B is nk x nj. Row contiguous. */
    
    dec %r10
    jg .Loop_j
    
    /* Advance A and C to next row */
    add 8(%rsp), %rdx
    /* Add nj*8 to C */
    mov 0(%rsp), %rcx
    add %rcx, %r15
    
    dec %rax
    jg .Loop_i
    
    pop %rbx
    pop %rbp
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    ret
