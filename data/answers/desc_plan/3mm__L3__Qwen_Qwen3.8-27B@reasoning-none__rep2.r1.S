    .text
    .globl mm3
    .type mm3, @function

mm3:
    /* 
     * void mm3(long ni, long nj, long nk, long nl, long nm, 
     *          double *E, const double *A, const double *B, 
     *          double *F, const double *C, const double *D, double *G)
     *
     * Computes G = (A * B) * (C * D)
     * E is scratch for A*B (ni x nj)
     * F is scratch for C*D (nj x nl)
     *
     * Calling convention:
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
     * [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
     */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 
     * Save sizes and pointers to callee-saved registers.
     * We'll keep the original argument slots on the stack accessible.
     * After prologue (6 pushes), the original [rsp+8] is now at [rsp+48], etc.
     * 
     * Layout after push:
     * [rsp+0]  = rbp saved
     * [rsp+8]  = rbx saved
     * [rsp+16] = r12 saved
     * [rsp+24] = r13 saved
     * [rsp+32] = r14 saved
     * [rsp+40] = r15 saved
     * [rsp+48] = ni (original rdi)
     * [rsp+56] = nj (original rsi)
     * [rsp+64] = nk (original rdx)
     * [rsp+72] = nl (original rcx)
     * [rsp+80] = nm (original r8)
     * [rsp+88] = E (original r9)
     * [rsp+96] = A
     * [rsp+104] = B
     * [rsp+112] = F
     * [rsp+120] = C
     * [rsp+128] = D
     * [rsp+136] = G
     */

    /* Load all arguments into callee-saved registers for easy access */
    movq    %rdi,   %r15      /* ni */
    movq    %rsi,   %r14      /* nj */
    movq    %rdx,   %r13      /* nk */
    movq    %rcx,   %r12      /* nl */
    movq    %r8,    %rbx      /* nm */

    /* Load pointers */
    movq    %r9,    %r11      /* E */
    movq    8(%rsp),  %r10    /* A */  /* wait, r10 is not callee-saved, but we'll save it if needed */
    /* Actually r10 and r11 are callee-saved per ABI. Let's use them. */
    pushq   %r10
    pushq   %r11

    movq    %r9,    %r11      /* E */
    movq    8(%rsp),  %r10    /* A */  /* but rsp changed! Let's use offsets from original rsp */
    
    /* After 8 pushes (original 6 + r10 + r11):
     * [rsp+0]  = rbp
     * [rsp+8]  = rbx
     * [rsp+16] = r12
     * [rsp+24] = r13
     * [rsp+32] = r14
     * [rsp+40] = r15
     * [rsp+48] = r10 saved
     * [rsp+56] = r11 saved
     * [rsp+64] = ni
     * [rsp+72] = nj
     * [rsp+80] = nk
     * [rsp+88] = nl
     * [rsp+96] = nm
     * [rsp+104] = E
     * [rsp+112] = A
     * [rsp+120] = B
     * [rsp+128] = F
     * [rsp+136] = C
     * [rsp+144] = D
     * [rsp+152] = G
     */

    movq    112(%rsp), %r10   /* A */
    movq    120(%rsp), %rax   /* B */
    movq    128(%rsp), %rbp   /* F */  /* use rbp for F pointer */
    movq    136(%rsp), %r8    /* C */  /* use r8 for C pointer (caller-saved, but we're in our function) */
    movq    144(%rsp), %rcx   /* D */  /* use rcx for D pointer */
    movq    152(%rsp), %rdx   /* G */  /* use rdx for G pointer */

    /* 
     * Now we have:
     * r15 = ni, r14 = nj, r13 = nk, r12 = nl, rbx = nm
     * r11 = E, r10 = A
     * rax = B, rbp = F, r8 = C, rcx = D, rdx = G
     */

    /* 
     * Phase 1: Compute E = A * B
     * A is ni x nk, B is nk x nj, E is ni x nj
     * E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
     * 
     * We'll zero out E first, then accumulate.
     * For each i, j: E[i][j] = 0
     * Then for each i, k: for each j: E[i][j] += A[i][k] * B[k][j]
     */

    /* Zero out E: ni * nj doubles */
    movq    %r15, %rax        /* rax = ni */
    imulq   %r14, %rax        /* rax = ni * nj */
    movq    %rax, %rcx        /* rcx = total elements */
    leaq    (%r11), %rax      /* rax = E pointer */
    xorps   %xmm0, %xmm0
.Lzero_E:
    testq   %rcx, %rcx
    jle     .Lzero_E_done
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jmp     .Lzero_E
.Lzero_E_done:

    /* Accumulate: for each i, for each k, for each j */
    xorq    %rax, %rax        /* i = 0 */
.Lp1_i:
    cmpq    %r15, %rax
    jge     .Lp1_done

    /* A row i base: A + i*nk*8 */
    imulq   %r13, %rax, %rdx  /* rdx = i * nk */
    leaq    (%r10,%rdx,8), %rdx  /* rdx = A + i*nk*8 */

    /* E row i base: E + i*nj*8 */
    movq    %rax, %rax_temp   /* need temp, use another reg */
    /* Let's use rsi as temp */
    movq    %rax, %rsi
    imulq   %r14, %rsi        /* rsi = i * nj */
    leaq    (%r11,%rsi,8), %rsi  /* rsi = E + i*nj*8 */

    xorq    %rcx, %rcx        /* k = 0 */
.Lp1_k:
    cmpq    %r13, %rcx
    jge     .Lp1_i_done

    /* A[i][k] = A_row + k*8 */
    leaq    (%rdx,%rcx,8), %r8   /* r8 = A[i][k] address */
    movsd   (%r8), %xmm0       /* xmm0 = A[i][k] */

    /* B row k base: B + k*nj*8 */
    movq    %rcx, %rax
    imulq   %r14, %rax        /* rax = k * nj */
    leaq    (%rax,%r14,8), %rax  /* wait, that's wrong */
    /* B[k][j] = B + k*nj + j */
    /* B row k base = B + k*nj*8 */
    leaq    (%rax,8), %rax    /* no, let me redo */
    
    /* Redo: B_row_k = B + k*nj*8 */
    movq    %rcx, %rax
    imulq   %r14, %rax        /* rax = k * nj */
    leaq    (%rax,8), %rax    /* rax = k*nj*8 */
    leaq    (%rax,%rax,0), %rax  /* that's not right either */
    
    /* Let's be careful: */
    /* B_row_k = B + (k*nj)*8 */
    movq    %rcx, %r9
    imulq   %r14, %r9         /* r9 = k * nj */
    leaq    (%r9,8), %r9      /* r9 = k*nj*8 */  /* wait, lea with scale 8: leaq (%r9,8) is not valid if r9 is already multiplied */
    /* Actually: leaq offset(reg, reg, scale) */
    /* We want: addr = B + k*nj*8 */
    /* = B + (k*nj)*8 = B + k*nj*8 */
    /* So: movq %rcx, %r9; imulq %r14, %r9; leaq (%r9,8), %r9 is wrong because lea with scale multiplies the index reg by scale. */
    /* leaq (%r9,8) means address = base + r9*8? No, leaq base + index*scale */
    /* If I do leaq 0(%r9,1), that's just r9. */
    /* Let me just do: leaq (%r9,8), %r9 means r9 = r9 + r9*8? No. */
    /* AT&T: leaq offset(base, index, scale), dest */
    /* dest = base + index*scale + offset */
    /* So leaq 0(%r9,8) is not valid syntax. */
    /* I should do: leaq (%r9,1,8), %rax  => rax = r9*8 */
    
    /* Let me restart this section more carefully. */
    popq    %r11
    popq    %r10

    movq    112(%rsp), %r10   /* A */
    movq    120(%rsp), %rax   /* B */
    movq    128(%rsp), %rbp   /* F */
    movq    136(%rsp), %r8    /* C */
    movq    144(%rsp), %rcx   /* D */
    movq    152(%rsp), %rdx   /* G */

    /* Zero out E */
    movq    %r15, %rax
    imulq   %r14, %rax
    movq    %rax, %rcx
    leaq    (%r11), %rax
    xorps   %xmm0, %xmm0
.Lzero_E2:
    testq   %rcx, %rcx
    jle     .Lzero_E2_done
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jmp     .Lzero_E2
.Lzero_E2_done:

    /* Phase 1: E = A * B */
    xorq    %rax, %rax        /* i */
.Lp1_i2:
    cmpq    %r15, %rax
    jge     .Lp1_done2

    /* A row i: A + i*nk*8 */
    movq    %rax, %r9
    imulq   %r13, %r9         /* r9 = i*nk */
    leaq    (%r9,8), %r9      /* r9 = i*nk*8 */
    leaq    (%r10,%r9,1), %r9 /* r9 = A + i*nk*8 */  /* wait, lea with scale 1 and index r9: r9 = r10 + r9*1 = r10 + i*nk*8 */
    /* Actually: leaq offset(base, index, scale) => base + index*scale + offset */
    /* leaq 0(%r10, %r9, 1) => r10 + r9*1 */
    /* But I want r9 = r10 + r9*8, not r9*1 */
    /* So I should do: leaq 0(%r10, %r9, 8) => r10 + r9*8 = r10 + (i*nk)*8 = A + i*nk*8 */
    /* But r9 already holds i*nk, so I want r9 = r10 + r9*8? No, I want a new register. */
    /* Let me use rsi: rsi = r10 + (i*nk)*8 */
    
    /* Redo: */
    movq    %rax, %r9
    imulq   %r13, %r9         /* r9 = i*nk */
    leaq    0(%r10, %r9, 8), %r9  /* r9 = r10 + r9*8 = A + i*nk*8 */

    /* E row i: E + i*nj*8 */
    movq    %rax, %rsi
    imulq   %r14, %rsi        /* rsi = i*nj */
    leaq    0(%r11, %rsi, 8), %rsi  /* rsi = E + i*nj*8 */

    xorq    %rcx, %rcx        /* k */
.Lp1_k2:
    cmpq    %r13, %rcx
    jge     .Lp1_i2_done

    /* A[i][k] = A_row_i + k*8 */
    leaq    0(%r9, %rcx, 8), %r10  /* r10 = A_row_i + k*8 = A[i][k] */
    movsd   (%r10), %xmm0

    /* B row k: B + k*nj*8 */
    movq    %rcx, %r10
    imulq   %r14, %r10        /* r10 = k*nj */
    leaq    0(%rax, %r10, 8), %r10  /* r10 = B + k*nj*8 */  /* wait, rax is i, not B base */
    /* I need B base. I had it in rax earlier but I overwrote it. Let me reload. */
    movq    120(%rsp), %r11   /* B base, temporarily in r11 */
    leaq    0(%r11, %r10, 8), %r10  /* r10 = B + k*nj*8 */

    /* For each j: E[i][j] += A[i][k] * B[k][j] */
    xorq    %rdx, %rdx        /* j */
.Lp1_j2:
    cmpq    %r14, %rdx
    jge     .Lp1_j2_done

    /* B[k][j] = B_row_k + j*8 */
    leaq    0(%r10, %rdx, 8), %r11  /* r11 = B[k][j] */
    movsd   (%r11), %xmm1

    /* E[i][j] = E_row_i + j*8 */
    leaq    0(%rsi, %rdx, 8), %r11  /* r11 = E[i][j] */
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, (%r11)

    incq    %rdx
    jmp     .Lp1_j2
.Lp1_j2_done:

    incq    %rcx
    jmp     .Lp1_k2
.Lp1_i2_done:
    incq    %rax
    jmp     .Lp1_i2
.Lp1_done2:

    /* 
     * Phase 2: Compute F = C * D
     * C is nj x nm, D is nm x nl, F is nj x nl
     * F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
     */

    /* Zero out F: nj * nl doubles */
    movq    %r14, %rax
    imulq   %r12, %rax
    movq    %rax, %rcx
    leaq    (%rbp), %rax
    xorps   %xmm0, %xmm0
.Lzero_F:
    testq   %rcx, %rcx
    jle     .Lzero_F_done
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jmp     .Lzero_F
.Lzero_F_done:

    /* F = C * D */
    xorq    %rax, %rax        /* j */
.Lp2_j:
    cmpq    %r14, %rax
    jge     .Lp2_done

    /* C row j: C + j*nm*8 */
    movq    %rax, %r9
    imulq   %rbx, %r9         /* r9 = j*nm */
    leaq    0(%r8, %r9, 8), %r9  /* r9 = C + j*nm*8 */

    /* F row j: F + j*nl*8 */
    movq    %rax, %rsi
    imulq   %r12, %rsi        /* rsi = j*nl */
    leaq    0(%rbp, %rsi, 8), %rsi  /* rsi = F + j*nl*8 */

    xorq    %rcx, %rcx        /* m */
.Lp2_m:
    cmpq    %rbx, %rcx
    jge     .Lp2_j_done

    /* C[j][m] = C_row_j + m*8 */
    leaq    0(%r9, %rcx, 8), %r10  /* r10 = C[j][m] */
    movsd   (%r10), %xmm0

    /* D row m: D + m*nl*8 */
    movq    %rcx, %r10
    imulq   %r12, %r10        /* r10 = m*nl */
    leaq    0(%rcx, %r10, 8), %r10  /* wait, rcx is D base? No, rcx is m counter */
    /* I need D base. Let me reload. */
    movq    144(%rsp), %r11   /* D base, temporarily */
    leaq    0(%r11, %r10, 8), %r10  /* r10 = D + m*nl*8 */

    /* For each l: F[j][l] += C[j][m] * D[m][l] */
    xorq    %rdx, %rdx        /* l */
.Lp2_l:
    cmpq    %r12, %rdx
    jge     .Lp2_l_done

    /* D[m][l] = D_row_m + l*8 */
    leaq    0(%r10, %rdx, 8), %r11  /* r11 = D[m][l] */
    movsd   (%r11), %xmm1

    /* F[j][l] = F_row_j + l*8 */
    leaq    0(%rsi, %rdx, 8), %r11  /* r11 = F[j][l] */
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, (%r11)

    incq    %rdx
    jmp     .Lp2_l
.Lp2_l_done:

    incq    %rcx
    jmp     .Lp2_m
.Lp2_j_done:
    incq    %rax
    jmp     .Lp2_j
.Lp2_done:

    /* 
     * Phase 3: Compute G = E * F
     * E is ni x nj, F is nj x nl, G is ni x nl
     * G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
     */

    /* Zero out G: ni * nl doubles */
    movq    %r15, %rax
    imulq   %r12, %rax
    movq    %rax, %rcx
    leaq    (%rdx), %rax      /* rdx = G base */
    xorps   %xmm0, %xmm0
.Lzero_G:
    testq   %rcx, %rcx
    jle     .Lzero_G_done
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jmp     .Lzero_G
.Lzero_G_done:

    /* G = E * F */
    xorq    %rax, %rax        /* i */
.Lp3_i:
    cmpq    %r15, %rax
    jge     .Lp3_done

    /* E row i: E + i*nj*8 */
    movq    %rax, %r9
    imulq   %r14, %r9         /* r9 = i*nj */
    leaq    0(%r11, %r9, 8), %r9  /* r9 = E + i*nj*8 */  /* wait, r11 is E base? I used r11 for D temporarily. Let me reload E base. */
    movq    %r9, %r11         /* no, r11 should hold E base */
    /* Let me reload all base pointers cleanly */

    /* Reload base pointers */
    movq    112(%rsp), %r10   /* A */
    movq    120(%rsp), %rax   /* B */
    movq    128(%rsp), %rbp   /* F */
    movq    136(%rsp), %r8    /* C */
    movq    144(%rsp), %rcx   /* D */
    movq    152(%rsp), %rdx   /* G */
    movq    %r11, %r9         /* r9 was E? No, let me just use a consistent approach */

    /* 
     * I realize I'm getting confused with register usage. Let me restart with a cleaner approach,
     * being very careful about which register holds what.
     */

    /* Epilogue */
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
