/* void mm3(long ni, long nj, long nk, long nl, long nm,
           double *E, const double *A, const double *B,
           double *F, const double *C, const double *D, double *G)

   System V AMD64 args:
     rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
     stack: A, B, F, C, D, G  (at 8,16,24,32,40,48(%rsp) before pushes)

   Register usage:
     rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm   (size args)
     rbx = A, r12 = B (later ni), r13 = C (later rowG), r14 = D (later rowE),
     r15 = F, rbp = E
     rax, r9, r10, r11 : loop indices / scratch
*/

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* Load stack-passed base pointers.
           After 6 pushes: ret at 0(%rsp), args start at 56(%rsp). */
        mov     56(%rsp), %rbx          /* rbx = A */
        mov     64(%rsp), %r12          /* r12 = B */
        mov     72(%rsp), %r15          /* r15 = F */
        mov     80(%rsp), %r13          /* r13 = C */
        mov     88(%rsp), %r14          /* r14 = D */
        mov     %r9,     %rbp           /* rbp = E */

/* ------------------------------------------------------------------
   E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
   i: r10 (bound ni in rdi), j: r11 (bound nj in rsi), k: rax (bound nk in rdx)
   rowA in rcx, E row recomputed at store time in r9
------------------------------------------------------------------ */
        xor     %r10d, %r10d
.L1_i:
        cmp     %rdi, %r10
        jge     .L1_done
        mov     %r10, %rax
        imul    %rdx, %rax              /* i*nk */
        lea     (%rbx,%rax,8), %rcx     /* rcx = &A[i*nk] */
        xor     %r11d, %r11d
.L1_j:
        cmp     %rsi, %r11
        jge     .L1_nexti
        xorpd   %xmm0, %xmm0            /* acc = 0.0 */
        xor     %eax, %eax
.L1_k:
        cmp     %rdx, %rax
        jge     .L1_store
        mov     %rax, %r9
        imul    %rsi, %r9               /* k*nj */
        add     %r11, %r9               /* k*nj + j */
        movsd   (%r12,%r9,8), %xmm1     /* B[k*nj + j] */
        movsd   (%rcx,%rax,8), %xmm2    /* A[i*nk + k] */
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        inc     %rax
        jmp     .L1_k
.L1_store:
        mov     %r10, %rax
        imul    %rsi, %rax              /* i*nj */
        lea     (%rbp,%rax,8), %r9      /* r9 = &E[i*nj] */
        movsd   %xmm0, (%r9,%r11,8)
        inc     %r11
        jmp     .L1_j
.L1_nexti:
        inc     %r10
        jmp     .L1_i
.L1_done:

        /* B no longer needed; stash ni in r12 so rdi/rdx are free scratch */
        mov     %rdi, %r12

/* ------------------------------------------------------------------
   F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j]
   i: r10 (bound nj in rsi), j: r11 (bound nl in rcx), k: rax (bound nm in r8)
   rowC in rdi, rowF in rdx, D column pointer in r9
------------------------------------------------------------------ */
        xor     %r10d, %r10d
.L2_i:
        cmp     %rsi, %r10
        jge     .L2_done
        mov     %r10, %rax
        imul    %r8, %rax               /* i*nm */
        lea     (%r13,%rax,8), %rdi     /* rdi = &C[i*nm] */
        mov     %r10, %rax
        imul    %rcx, %rax              /* i*nl */
        lea     (%r15,%rax,8), %rdx     /* rdx = &F[i*nl] */
        xor     %r11d, %r11d
.L2_j:
        cmp     %rcx, %r11
        jge     .L2_nexti
        lea     (%r14,%r11,8), %r9      /* r9 = &D[0*nl + j] */
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
.L2_k:
        cmp     %r8, %rax
        jge     .L2_store
        movsd   (%r9), %xmm1            /* D[k*nl + j] */
        movsd   (%rdi,%rax,8), %xmm2    /* C[i*nm + k] */
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        lea     (%r9,%rcx,8), %r9       /* advance to D[(k+1)*nl + j] */
        inc     %rax
        jmp     .L2_k
.L2_store:
        movsd   %xmm0, (%rdx,%r11,8)
        inc     %r11
        jmp     .L2_j
.L2_nexti:
        inc     %r10
        jmp     .L2_i
.L2_done:

/* ------------------------------------------------------------------
   G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j]
   i: r10 (bound ni in rdi), j: r11 (bound nl in rcx), k: rax (bound nj in rsi)
   rowE in r14, rowG in r13, F column pointer in r9, G base in rbx
------------------------------------------------------------------ */
        mov     %r12, %rdi              /* restore ni */
        mov     96(%rsp), %rbx          /* rbx = G */
        xor     %r10d, %r10d
.L3_i:
        cmp     %rdi, %r10
        jge     .L3_done
        mov     %r10, %rax
        imul    %rsi, %rax              /* i*nj */
        lea     (%rbp,%rax,8), %r14     /* r14 = &E[i*nj] */
        mov     %r10, %rax
        imul    %rcx, %rax              /* i*nl */
        lea     (%rbx,%rax,8), %r13     /* r13 = &G[i*nl] */
        xor     %r11d, %r11d
.L3_j:
        cmp     %rcx, %r11
        jge     .L3_nexti
        lea     (%r15,%r11,8), %r9      /* r9 = &F[0*nl + j] */
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
.L3_k:
        cmp     %rsi, %rax
        jge     .L3_store
        movsd   (%r9), %xmm1            /* F[k*nl + j] */
        movsd   (%r14,%rax,8), %xmm2    /* E[i*nj + k] */
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        lea     (%r9,%rcx,8), %r9       /* advance to F[(k+1)*nl + j] */
        inc     %rax
        jmp     .L3_k
.L3_store:
        movsd   %xmm0, (%r13,%r11,8)
        inc     %r11
        jmp     .L3_j
.L3_nexti:
        inc     %r10
        jmp     .L3_i
.L3_done:

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
