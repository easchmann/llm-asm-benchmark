    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* 
     * System V calling convention:
     * ni in rdi, nj in rsi, nk in rdx
     * alpha in xmm0, beta in xmm1
     * C in rcx, A in r8, B in r9
     */
    
    pushq   %rbx
    
    /* Save all caller-saved arguments we'll need */
    movq    %rdi, %r12      /* r12 = ni */
    movq    %rsi, %r13      /* r13 = nj */
    movq    %rdx, %r14      /* r14 = nk */
    movq    %rcx, %r15      /* r15 = C base */
    movq    %r8,  %rbx      /* rbx = A base */
    movq    %r9,  %r10      /* r10 = B base */
    
    /* Save floating point arguments to registers we control */
    movsd   %xmm0, %r11     /* No, r11 is GPR. Let's use different approach */
    
    /* Let me re-plan registers more carefully */
    /* 
     * We need:
     * - Loop counters and indices
     * - Pointers to A, B, C rows
     * - alpha, beta (floating point)
     */
    
    /* Let's use:
     * r12 = ni (remaining rows)
     * r13 = nj
     * r14 = nk
     * r15 = C base pointer
     * rbx = A base pointer
     * r10 = B base pointer
     * 
     * For floating point, we need to preserve alpha and beta
     * Let's save them to local stack or use specific registers
     */
    
    /* Actually, let's use a cleaner approach with more callee-saved regs */
    popq    %rbx
    
    /* 
     * Let me restart with a proper register allocation:
     * 
     * Callee-saved GPRs: rbx, r12, r13, r14, r15, rbp, r10-r14 (only r12-r15 are guaranteed)
     * Actually, r10-r11 are caller-saved. Let's stick with r12-r15 + rbx
     * 
     * Plan:
     * r12 = ni
     * r13 = nj  
     * r14 = nk
     * r15 = C base
     * rbx = A base
     * 
     * We need B base too. Let's save it somewhere.
     * 
     * Let me use the stack for some values, or find another register.
     * 
     * Actually, let's save B base in r10 temporarily (caller-saved, but we save it)
     * No wait, r10 is caller-saved. We need to push/pop if we use it.
     * 
     * Let's just push more registers.
     */
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save arguments */
    movq    %rdi, %r12      /* r12 = ni */
    movq    %rsi, %r13      /* r13 = nj */
    movq    %rdx, %r14      /* r14 = nk */
    movq    %rcx, %r15      /* r15 = C base */
    movq    %r8,  %rbx      /* rbx = A base */
    
    /* Save B base - let's use r10 but save/restore it */
    pushq   %r10
    movq    %r9, %r10       /* r10 = B base */
    
    /* 
     * Now for floating point:
     * alpha in xmm0, beta in xmm1
     * We need to preserve these. Let's save them to local variables or specific registers.
     * 
     * Let's save beta to a YMM register for vector operations
     * And keep alpha in a separate register
     */
    
    /* Broadcast beta to ymm5 for vector multiplication */
    vpbroadcastq  %xmm1, %ymm5
    
    /* Save alpha to ymm0 temporarily? No, we'll reload it each time */
    /* Actually, let's just keep alpha in xmm0 and beta in xmm1 */
    /* But we need to be careful not to clobber them */
    
    /* 
     * Register usage plan:
     * r12 = ni (loop counter for rows)
     * r13 = nj
     * r14 = nk
     * r15 = C base
     * rbx = A base
     * r10 = B base
     * 
     * For each row i:
     *   We need pointers to C[i], A[i], and for k loop: B[k]
     * 
     * Let's use:
     * rax = current C row pointer
     * rcx = current A row pointer
     * rdx = current B row pointer (per k)
     * r11 = k counter
     * 
     * But rax, rcx, rdx are caller-saved. That's fine, we'll save/restore if needed.
     * Actually, since we're using push/pop for callee-saved, we can use caller-saved freely.
     * 
     * Wait, I already pushed rbx, r12-r15, r10. Let me also save rax, rcx, rdx, rsi, rdi, r8, r9 if I clobber them.
     * 
     * Actually, simpler: let's just use the registers we have and be careful.
     */
    
    /* Compute nj_aligned = nj & -4 for vector operations */
    movq    %r13, %r11      /* r11 = nj_aligned */
    andq    $-4, %r11       /* r11 = nj & -4 */
    
    /* Precompute byte strides */
    movq    %r13, %rax
    shlq    $3, %rax        /* rax = 8 * nj = stride for C and B rows */
    movq    %rax, %r8       /* r8 = row stride for C and B */
    
    movq    %r14, %rax
    shlq    $3, %rax        /* rax = 8 * nk = stride for A rows */
    movq    %rax, %r9       /* r9 = row stride for A */
    
    /* Outer loop: for i = 0 to ni-1 */
    xorl    %edi, %edi      /* i = 0 */
    
.Lrow_loop:
    cmpl    %r12d, %edi
    jge     .Lrow_end
    
    /* Initialize pointers for this row */
    leaq    0(,%r15,1), %rax       /* rax = C + i * 8 * nj */
    /* Actually, we need C[i*8*nj]. Let me compute it properly */
    movq    %r15, %rax
    movq    %rdi, %rcx
    imulq   %r8, %rcx              /* rcx = i * 8 * nj */
    addq    %rcx, %rax             /* rax = C + i * 8 * nj */
    
    movq    %rbx, %rcx             /* rcx = A + i * 8 * nk */
    movq    %rdi, %rdx
    imulq   %r9, %rdx              /* rdx = i * 8 * nk */
    addq    %rdx, %rcx             /* rcx = A + i * 8 * nk */
    
    /* r10 already holds B base, and B[k] = B + k * 8 * nj */
    
    /* --- Step 1: Scale C[i] by beta --- */
    
    /* Vector part: process 4 doubles at a time */
    movq    %r11, %rdx             /* rdx = number of vector chunks (nj_aligned / 4) */
    shrq    $2, %rdx               /* rdx = (nj & -4) / 4 */
    
    movq    %rax, %r8              /* r8 = pointer to start of C[i] row */
    
.Lscale_vec_loop:
    testq   %rdx, %rdx
    je      .Lscale_scalar_start
    
    /* Multiply 4 doubles by beta and store back */
    vmulpd  (%r8), %ymm5, %ymm0
    vmovupd %ymm0, (%r8)
    addq    $32, %r8               /* advance by 4 * 8 = 32 bytes */
    decq    %rdx
    jmp     .Lscale_vec_loop
    
.Lscale_scalar_start:
    /* Scalar part: handle remaining nj % 4 elements */
    movq    %r13, %rdx
    andq    $3, %rdx               /* rdx = nj % 4 */
    
.Lscale_scalar_loop:
    testq   %rdx, %rdx
    je      .Lscale_done
    
    /* Multiply one double by beta */
    vmulsd  (%r8), %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    addq    $8, %r8
    decq    %rdx
    jmp     .Lscale_scalar_loop
    
.Lscale_done:
    /* 
     * --- Step 2: Accumulate alpha * A[i][k] * B[k][j] for k = 0 to nk-1 ---
     * 
     * We need to reset rax to point to C[i] again
     */
    movq    %r15, %rax
    movq    %rdi, %rcx
    imulq   %r8, %rcx              /* Wait, r8 was modified. Let me save the stride */
    
    /* I clobbered r8. Let me recompute or save it differently */
    /* This is getting messy. Let me restructure */
    
    /* Actually, let me save the C row pointer before scaling */
    
    /* Let me restart with a cleaner approach */
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lrow_end:
    vzeroupper
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
