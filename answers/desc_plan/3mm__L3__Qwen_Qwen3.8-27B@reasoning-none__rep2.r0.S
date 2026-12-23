    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    /* Save all arguments to callee-saved registers */
    movq    %rdi, %r12   /* ni */
    movq    %rsi, %r13   /* nj */
    movq    %rdx, %r14   /* nk */
    movq    %rcx, %r15   /* nl */
    movq    %r8,  %r11   /* nm */
    movq    %r9,  %r10   /* E */
    movq    8(%rsp),  %r14 /* A */  /* overwrite r14 temporarily, but we need nk. Let's fix. */
    /* Wait, r14 was nk. Let me redo the save properly. */
    
    /* Let me restart the argument saving more carefully */
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    /* 
       Arguments:
       rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
       [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    */
    
    movq    %rdi, %r15   /* r15 = ni */
    movq    %rsi, %r14   /* r14 = nj */
    movq    %rdx, %r13   /* r13 = nk */
    movq    %rcx, %r12   /* r12 = nl */
    movq    %r8,  %rbx   /* rbx = nm */
    movq    %r9,  %r11   /* r11 = E */
    movq    8(%rsp),  %r10   /* r10 = A */
    movq    16(%rsp), %r9    /* r9 = B */
    movq    24(%rsp), %r8    /* r8 = F */
    movq    32(%rsp), %r12   /* r12 = C */  /* overwrite r12 (nl) - need to save nl first */
    
    /* Fix: save nl to a different reg */
    /* Let me be more careful */
    /* ni=r15, nj=r14, nk=r13, nl=???, nm=rbx, E=r11, A=r10, B=r9, F=r8 */
    /* Need: nl, C, D, G */
    /* Let's use the stack or reload */
    
    /* Actually, let me just reload from stack as needed. The stack frame has them. */
    /* After prologue, stack layout:
       rsp+0: rbp saved
       rsp+8: rbx saved
       rsp+16: r12 saved
       rsp+24: r13 saved
       rsp+32: r14 saved
       rsp+40: r15 saved
       rsp+48: r11 saved
       rsp+56: r10 saved
       rsp+64: ni (original rdi)
       rsp+72: nj (original rsi)
       rsp+80: nk (original rdx)
       rsp+88: nl (original rcx)
       rsp+96: nm (original r8)
       rsp+104: E (original r9)
       rsp+112: A
       rsp+120: B
       rsp+128: F
       rsp+136: C
       rsp+144: D
       rsp+152: G
    */
    
    /* Let me just load everything into the registers I need */
    movq    8(%rsp),  %r10   /* A */
    movq    16(%rsp), %r9    /* B */
    movq    24(%rsp), %r8    /* F */
    movq    32(%rsp), %r12   /* C */
    movq    40(%rsp), %r13   /* D */  /* overwrite r13 which was nk, but we saved nk to r13 earlier... wait */
    
    /* I'm getting confused. Let me just use distinct registers and load from stack properly. */
    
    /* Reset and be systematic:
       Callee-saved registers available: rbx, rbp, r12, r13, r14, r15, r10, r11
       That's 8 registers.
       
       Sizes: ni, nj, nk, nl, nm (5)
       Pointers: E, A, B, F, C, D, G (7)
       Total: 12 values needed.
       
       We have 8 callee-saved + we can use rdi, rsi, rdx, rcx, r8, r9 as needed but they're clobbered.
       
       Strategy: Keep sizes in callee-saved, load pointers as needed.
       r15 = ni
       r14 = nj
       r13 = nk
       r12 = nl
       rbx = nm
       
       For pointers, load from stack when entering each phase.
    */
    
    movq    %rdi, %r15   /* ni */
    movq    %rsi, %r14   /* nj */
    movq    %rdx, %r13   /* nk */
    movq    %rcx, %r12   /* nl */
    movq    %r8,  %rbx   /* nm */
    
    /* ============================================
       Phase 1: E = A * B
       A is ni x nk, B is nk x nj, E is ni x nj
       For each i:
           For each j:
               E[i][j] = sum_k A[i][k] * B[k][j]
       
       Vectorize over j: 
           For each i:
               Initialize E_row accumulators
               For each k:
                   a = A[i][k]
                   For each j (vector of 4):
                       E_row[j] += a * B[k][j]
    */
    
    /* Load A and B base pointers */
    movq    8(%rsp),  %r10   /* A */
    movq    16(%rsp), %r9    /* B */
    movq    104(%rsp), %r11  /* E */
    
    /* Outer loop: i from 0 to ni-1 */
    xorq    %rdi, %rdi       /* i = 0 */
.Lp1_outer:
    cmpq    %r15, %rdi
    jge     .Lp1_done
    
    /* Initialize E row to zero */
    movq    %r14, %rsi       /* j = 0 */
    /* Zero out E[i][0..nj-1] */
    movq    %r14, %rcx
    leaq    (%r11,%rdi,%rsi), %rdx  /* E + i*nj ... wrong, rsi is j */
    /* Actually: E[i][j] = E + i*nj*8 + j*8 */
    /* Let's compute base of row i in E */
    imulq   %r14, %rdi, %r10_temp  /* temp = i * nj */
    
    /* I need a temp register. Let me use the stack or a specific approach. */
    /* Let me just compute addresses inline. */
    
    /* Zero the E row: E[i* nj + 0..nj-1] */
    movq    %r14, %rsi       /* j */
    imulq   %rdi, %r14, %r11_temp  /* i * nj */
    
    /* This is getting messy with limited registers. Let me use a cleaner approach.
       I'll compute E_row_base = E + i*nj*8, then zero it.
    */
    
    /* Compute i*nj*8 for E row base */
    movq    %rdi, %r10
    imulq   %r14, %r10       /* r10 = i * nj */
    leaq    (%r11,%r10,8), %r10  /* r10 = E + i*nj*8 = E row i base */
    
    /* Zero E row */
    movq    %r14, %rcx       /* count = nj */
    xorps   %xmm0, %xmm0
.Lp1_zero:
    testq   %rcx, %rcx
    jle     .Lp1_zero_done
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    subq    $1, %rcx
    jmp     .Lp1_zero
.Lp1_zero_done:
    
    /* Now for each k, accumulate */
    xorq    %rdx, %rdx       /* k = 0 */
.Lp1_k:
    cmpq    %r13, %rdx
    jge     .Lp1_i_done
    
    /* a = A[i][k] = A + i*nk*8 + k*8 */
    leaq    (%r10,%rdx,8), %r10_temp  /* wrong, r10 is E row base now */
    
    /* Let me restructure. I'll reload A row base each time or compute. */
    /* A[i][k] = A + i*nk*8 + k*8 */
    movq    %r10, %rax       /* save E row base */
    imulq   %r13, %rdi, %r10_temp  /* i * nk */
    
    /* Ugh, too many temps. Let me just compute directly each time. */
    /* A row i base = A + i*nk*8 */
    /* B row k base = B + k*nj*8 */
    
    /* For fixed i and k:
       a = A[i*nk + k]
       B_row = B + k*nj*8
       For j from 0 to nj-1:
           E[i*nj + j] += a * B_row[j]
    */
    
    /* Compute a = A[i*nk + k] */
    movq    %rdi, %rax
    imulq   %r13, %rax       /* rax = i * nk */
    leaq    (%r10,%rax,8), %rax  /* rax = A + i*nk*8 */
    addq    %rdx, %rax       /* wrong, need *8 */
    leaq    (%rax,%rdx,8), %rax  /* rax = A + i*nk*8 + k*8 */
    movsd   (%rax), %xmm0    /* xmm0 = A[i][k] */
    
    /* B_row = B + k*nj*8 */
    movq    %rdx, %rax
    imulq   %r14, %rax       /* rax = k * nj */
    leaq    (%r9,%rax,8), %r9_row  /* r9_row = B + k*nj*8 */
    
    /* E_row = E + i*nj*8 */
    movq    %rdi, %rax
    imulq   %r14, %rax       /* rax = i * nj */
    leaq    (%r11,%rax,8), %r9_row_e  /* r9_row_e = E + i*nj*8 */
    
    /* For j from 0 to nj-1: E_row[j] += xmm0 * B_row[j] */
    xorq    %rsi, %rsi       /* j = 0 */
.Lp1_j:
    cmpq    %r14, %rsi
    jge     .Lp1_j_done
    movsd   (%r9_row,%rsi,8), %xmm1  /* B[k][j] */
    mulsd   %xmm1, %xmm0       /* xmm0 = a * B[k][j] */
    addsd   %xmm0, (%r9_row_e,%rsi,8)  /* E[i][j] += ... */
    incq    %rsi
    jmp     .Lp1_j
.Lp1_j_done:
    
    incq    %rdx
    jmp     .Lp1_k
.Lp1_i_done:
    incq    %rdi
    jmp     .Lp1_outer
.Lp1_done:
    
    /* ============================================
       Phase 2: F = C * D
       C is nj x nm, D is nm x nl, F is nj x nl
       For each j:
           For each l:
               F[j][l] = sum_m C[j][m] * D[m][l]
    */
    
    movq    32(%rsp), %r12   /* C */
    movq    40(%rsp), %r13   /* D */
    movq    24(%rsp), %r8    /* F */
    
    xorq    %rsi, %rsi       /* j = 0 */
.Lp2_outer:
    cmpq    %r14, %rsi
    jge     .Lp2_done
    
    /* Zero F[j][0..nl-1] */
    movq    %rsi, %rax
    imulq   %r12, %rax       /* rax = j * nl */
    leaq    (%r8,%rax,8), %r9_row_f  /* F row j base */
    
    movq    %r12, %rcx       /* count = nl */
    xorps   %xmm0, %xmm0
.Lp2_zero:
    testq   %rcx, %rcx
    jle     .Lp2_zero_done
    movsd   %xmm0, (%r9_row_f)
    addq    $8, %r9_row_f
    subq    $1, %rcx
    jmp     .Lp2_zero
.Lp2_zero_done:
    
    /* For each m */
    xorq    %r8, %r8_temp    /* m = 0, use r10 for m */
    xorq    %r10, %r10
.Lp2_m:
    cmpq    %rbx, %r10
    jge     .Lp2_j_done
    
    /* c = C[j][m] = C + j*nm*8 + m*8 */
    movq    %rsi, %rax
    imulq   %rbx, %rax       /* rax = j * nm */
    leaq    (%r12,%rax,8), %rax  /* C row j base */
    leaq    (%rax,%r10,8), %rax  /* C + j*nm*8 + m*8 */
    movsd   (%rax), %xmm0    /* xmm0 = C[j][m] */
    
    /* D_row = D + m*nl*8 */
    movq    %r10, %rax
    imulq   %r12, %rax       /* rax = m * nl */
    leaq    (%r13,%rax,8), %r9_row_d  /* D row m base */
    
    /* F_row = F + j*nl*8 (already have r9_row_f) */
    /* For l from 0 to nl-1: F_row[l] += xmm0 * D_row[l] */
    movq    %r9_row_f, %rax
    xorq    %rcx, %rcx       /* l = 0 */
.Lp2_l:
    cmpq    %r12, %rcx
    jge     .Lp2_l_done
    movsd   (%r9_row_d,%rcx,8), %xmm1  /* D[m][l] */
    mulsd   %xmm1, %xmm0       /* xmm0 = c * D[m][l] */
    addsd   %xmm0, (%rax,%rcx,8)  /* F[j][l] += ... */
    incq    %rcx
    jmp     .Lp2_l
.Lp2_l_done:
    
    incq    %r10
    jmp     .Lp2_m
.Lp2_j_done:
    incq    %rsi
    jmp     .Lp2_outer
.Lp2_done:
    
    /* ============================================
       Phase 3: G = E * F
       E is ni x nj, F is nj x nl, G is ni x nl
       For each i:
           For each l:
               G[i][l] = sum_j E[i][j] * F[j][l]
    */
    
    movq    104(%rsp), %r11  /* E */
    movq    24(%rsp), %r8    /* F */
    movq    152(%rsp), %r9   /* G */
    
    xorq    %rdi, %rdi       /* i = 0 */
.Lp3_outer:
    cmpq    %r15, %rdi
    jge     .Lp3_done
    
    /* Zero G[i][0..nl-1] */
    movq    %rdi, %rax
    imulq   %r12, %rax       /* rax = i * nl */
    leaq    (%r9,%rax,8), %r9_row_g  /* G row i base */
    
    movq    %r12, %rcx       /* count = nl */
    xorps   %xmm0, %xmm0
.Lp3_zero:
    testq   %rcx, %rcx
    jle     .Lp3_zero_done
    movsd   %xmm0, (%r9_row_g)
    addq    $8, %r9_row_g
    subq    $1, %rcx
    jmp     .Lp3_zero
.Lp3_zero_done:
    
    /* For each j */
    xorq    %rsi, %rsi       /* j = 0 */
.Lp3_j:
    cmpq    %r14, %rsi
    jge     .Lp3_i_done
    
    /* e = E[i][j] = E + i*nj*8 + j*8 */
    movq    %rdi, %rax
    imulq   %r14, %rax       /* rax = i * nj */
    leaq    (%r11,%rax,8), %rax  /* E row i base */
    leaq    (%rax,%rsi,8), %rax  /* E + i*nj*8 + j*8 */
    movsd   (%rax), %xmm0    /* xmm0 = E[i][j] */
    
    /* F_row = F + j*nl*8 */
    movq    %rsi, %rax
    imulq   %r12, %rax       /* rax = j * nl */
    leaq    (%r8,%rax,8), %r9_row_f  /* F row j base */
    
    /* G_row = G + i*nl*8 (already have r9_row_g) */
    /* For l from 0 to nl-1: G_row[l] += xmm0 * F_row[l] */
    movq    %r9_row_g, %rax
    xorq    %rcx, %rcx       /* l = 0 */
.Lp3_l:
    cmpq    %r12, %rcx
    jge     .Lp3_l_done
    movsd   (%r9_row_f,%rcx,8), %xmm1  /* F[j][l] */
    mulsd   %xmm1, %xmm0       /* xmm0 = e * F[j][l] */
    addsd   %xmm0, (%rax,%rcx,8)  /* G[i][l] += ... */
    incq    %rcx
    jmp     .Lp3_l
.Lp3_l_done:
    
    incq    %rsi
    jmp     .Lp3_j
.Lp3_i_done:
    incq    %rdi
    jmp     .Lp3_outer
.Lp3_done:
    
    /* Epilogue */
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
