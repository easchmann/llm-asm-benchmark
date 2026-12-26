/* mm3 -- G = (A * B) * (C * D)
 *
 * A is ni x nk, B is nk x nj  -> E is ni x nj  (scratch)
 * C is nj x nm, D is nm x nl  -> F is nj x nl  (scratch)
 * E is ni x nj, F is nj x nl  -> G is ni x nl  (output)
 * All matrices are row-major: element (i,j) of a c-column matrix is at i*c + j.
 *
 * GNU assembler, AT&T syntax, x86-64 SysV, uses AVX2 (incl. FMA).
 */

    .text
    .globl  mm3
    .type   mm3, @function

/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * Stack args:    A, B, F, C, D, G (each 8 bytes, starting at 8(%rsp) on entry)
 */
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rbx          /* ni */
    mov     %rsi, %rbp          /* nj */
    mov     %r9,  %r12          /* E */
    mov     %r8,  %r13          /* nm */
    mov     %rcx, %r14          /* nl */
                                /* stack offsets below: rsp = entry_rsp - 40 */
/* --- E = A * B : kernel(ni, nk, nj, A, B, E) --- */
    mov     %rbx, %rdi          /* rows  = ni */
    mov     %rdx, %rsi          /* inner = nk */
    mov     %rbp, %rdx          /* cols  = nj */
    mov     48(%rsp), %rcx      /* A */
    mov     56(%rsp), %r8       /* B */
    mov     %r12, %r9           /* E */
    call    .Lmm3_kernel

/* --- F = C * D : kernel(nj, nm, nl, C, D, F) --- */
    mov     %rbp, %rdi          /* rows  = nj */
    mov     %r13, %rsi          /* inner = nm */
    mov     %r14, %rdx          /* cols  = nl */
    mov     72(%rsp), %rcx      /* C */
    mov     80(%rsp), %r8       /* D */
    mov     64(%rsp), %r9       /* F */
    call    .Lmm3_kernel

/* --- G = E * F : kernel(ni, nj, nl, E, F, G) --- */
    mov     %rbx, %rdi          /* rows  = ni */
    mov     %rbp, %rsi          /* inner = nj */
    mov     %r14, %rdx          /* cols  = nl */
    mov     %r12, %rcx          /* E */
    mov     64(%rsp), %r8       /* F */
    mov     88(%rsp), %r9       /* G */
    call    .Lmm3_kernel

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/*----------------------------------------------------------------------
 * Local helper (no external symbol):  C = A * B
 *
 *   rdi = nI (rows of A, rows of C)
 *   rsi = nK (cols of A, rows of B, inner dimension)
 *   rdx = nJ (cols of B, cols of C)
 *   rcx = A  (nI x nK, row-major)
 *   r8  = B  (nK x nJ, row-major)
 *   r9  = C  (nI x nJ, row-major); every element is fully overwritten,
 *             so arbitrary initial garbage is fine.
 *
 * Algorithm (i, k, j order, vector inner loop over j, 4-wide FMA chunks):
 *   for i: for k: a = A[i][k]
 *           if k == 0: C[i][j]  = a * B[k][j]
 *           else:      C[i][j] += a * B[k][j]
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm4
 * Preserves: rbx, rbp, r12-r15
 *----------------------------------------------------------------------*/
.Lmm3_kernel:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx          /* rbx = nk */
    mov     %rdx, %rbp          /* rbp = nj */
    mov     %rdi, %r12          /* r12 = ni (row counter) */
    mov     %rcx, %r13          /* r13 = A */
    mov     %r8,  %r14          /* r14 = B */
    mov     %r9,  %r15          /* r15 = C */

    mov     %r13, %r10          /* r10 = current row of A */
    mov     %r15, %r11          /* r11 = current row of C */

.Li_loop:
    mov     %rbx, %rsi          /* k counter = nk */
    mov     $1, %ecx            /* flag: first k of this row -> store, not add */
    mov     %r10, %rax          /* rax walks the current A row (+8 per k) */
    mov     %r14, %rdi          /* rdi walks B rows (+nj*8 per k) */

.Lk_loop:
    vbroadcastsd    (%rax), %ymm0   /* ymm0 = A row k element in all lanes */

    mov     %r11, %r8           /* r8 = current position in C row */
    mov     %rbp, %rdx          /* j = nj */

.Lv_loop:
    cmp     $16, %rdx
    jb      .Lv_tail

    test    %rcx, %rcx
    jnz     .Lv_store

    /* accumulate: C += a * B */
    vmovupd (%rdi), %ymm1
    vmovupd (%r8),  %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* ymm2 = ymm0*ymm1 + ymm2 */
    vmovupd %ymm2, (%r8)

    vmovupd 32(%rdi), %ymm1
    vmovupd 32(%r8),  %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, 32(%r8)

    vmovupd 64(%rdi), %ymm1
    vmovupd 64(%r8),  %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, 64(%r8)

    vmovupd 96(%rdi), %ymm1
    vmovupd 96(%r8),  %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, 96(%r8)

    jmp     .Lv_next

.Lv_store:
    /* first k of the row: C = a * B, no dependence on old C contents */
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)

    vmovupd 32(%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r8)

    vmovupd 64(%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 64(%r8)

    vmovupd 96(%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 96(%r8)

.Lv_next:
    add     $128, %rdi
    add     $128, %r8
    sub     $16, %rdx
    jmp     .Lv_loop

.Lv_tail:
    test    %rdx, %rdx
    jz      .Lk_end

/* scalar tail: 0..15 remaining elements of the row */
.Lt_loop:
    vmovsd  (%rdi), %xmm1
    test    %rcx, %rcx
    jnz     .Lt_store

    vmovsd  (%r8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2   /* xmm2 = xmm0*xmm1 + xmm2 */
    vmovsd  %xmm2, (%r8)
    jmp     .Lt_next

.Lt_store:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)

.Lt_next:
    add     $8, %rdi
    add     $8, %r8
    dec     %rdx
    jnz     .Lt_loop

.Lk_end:
    xor     %ecx, %ecx          /* subsequent k values accumulate */
    add     $8, %rax            /* next element of A row */
    dec     %rsi                /* k-- */
    jnz     .Lk_loop

    lea     (%r10, %rbx, 8), %r10   /* advance to next A row (+= nk*8) */
    lea     (%r11, %rbp, 8), %r11   /* advance to next C row (+= nj*8) */
    dec     %r12                    /* i-- */
    jnz     .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
