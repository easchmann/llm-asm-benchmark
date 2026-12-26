/* void mm2(long ni, long nj, long nk, long nl,
             double alpha, double beta,
             double *tmp, const double *A, const double *B,
             const double *C, double *D)

   Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
   Phase 2: D[i][l]  = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]

   AVX2 + FMA, 4 doubles per vector, exact scalar tails.
   All row bases are recomputed per iteration from saved bases,
   so there is no reliance on pointer carry-over across loops. */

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
    push %rax                 /* scratch slot (tmp base); keeps rsp 16-aligned */

    /* Entry: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
               r8=tmp r9=A ; stack: B@64(%rsp) C@72(%rsp) D@80(%rsp) */
    mov  %rcx, %r15           /* nl                                        */
    mov  %rsi, %rbx           /* nj                                        */
    mov  %rdx, %r10           /* nk                                        */
    mov  %rdi, %r13           /* ni                                        */
    mov  64(%rsp), %r12       /* B base                                    */
    mov  72(%rsp), %rbp       /* C base                                    */
    mov  %r8, (%rsp)          /* tmp base                                  */
    mov  %r9, %r14            /* A base                                    */
    vmovapd %xmm0, %xmm6      /* alpha                                     */
    vmovapd %xmm1, %xmm7      /* beta                                      */
    vxorpd  %ymm3, %ymm3, %ymm3
    xor %r11d, %r11d          /* i = 0                                     */

/* ---------------- Phase 1: tmp = alpha * (A*B) ---------------- */
.Lp1i:
    /* tmp row base: r8 = tmp + i*nj*8 */
    mov  %r11, %rax
    imul %rbx, %rax
    shl  $3, %rax
    add  (%rsp), %rax
    mov  %rax, %r8

    /* A row base: r9 = A + i*nk*8 */
    mov  %r11, %rax
    imul %r10, %rax
    shl  $3, %rax
    add  %r14, %rax
    mov  %rax, %r9

    /* zero this tmp row (vector part) */
    mov  %r8, %rdx
    mov  %rbx, %rcx
    shr  $2, %rcx
    test %rcx, %rcx
    jz   .Lp1zt
.Lp1zv:
    vmovupd %ymm3, (%rdx)
    add  $32, %rdx
    dec  %rcx
    jnz  .Lp1zv
.Lp1zt:
    /* zero this tmp row (scalar tail, nj&3 elements) */
    mov  %rbx, %rcx
    and  $3, %rcx
    test %rcx, %rcx
    jz   .Lp1k
.Lp1ztl:
    vmovsd %xmm3, (%rdx)
    add  $8, %rdx
    dec  %rcx
    jnz  .Lp1ztl

.Lp1k:
    xor %esi, %esi            /* k = 0 */
.Lp1kl:
    /* B row pointer: rdi = B + k*nj*8 */
    mov  %rsi, %rax
    imul %rbx, %rax
    shl  $3, %rax
    add  %r12, %rax
    mov  %rax, %rdi

    /* a = alpha * A[i][k], broadcast */
    vmovsd (%r9,%rsi,8), %xmm5
    vmulsd %xmm6, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm1

    /* tmp pointer for this k */
    mov  %r8, %rdx

    /* vector j loop: floor(nj/4) blocks */
    mov  %rbx, %rax
    shr  $2, %rax
    test %rax, %rax
    jz   .Lp1t
.Lp1v:
    vmovupd (%rdx), %ymm0
    vfmadd231pd (%rdi), %ymm1, %ymm0
    vmovupd %ymm0, (%rdx)
    add  $32, %rdx
    add  $32, %rdi
    dec  %rax
    jnz  .Lp1v
.Lp1t:
    /* scalar tail: nj&3 elements */
    mov  %rbx, %rax
    and  $3, %rax
    test %rax, %rax
    jz   .Lp1kn
.Lp1tl:
    vmovsd (%rdx), %xmm2
    vfmadd231sd (%rdi), %xmm1, %xmm2
    vmovsd %xmm2, (%rdx)
    add  $8, %rdx
    add  $8, %rdi
    dec  %rax
    jnz  .Lp1tl
.Lp1kn:
    inc  %rsi
    cmp  %r10, %rsi
    jb   .Lp1kl

    inc  %r11
    cmp  %r13, %r11
    jb   .Lp1i

/* ---------------- Phase 2: D = beta*D + tmp*C ----------------- */
    mov  80(%rsp), %r14       /* D base                                    */
    vbroadcastsd %xmm7, %ymm4 /* beta broadcast                            */
    xor %r11d, %r11d          /* i = 0                                     */
.Lp2i:
    /* D row base: r12 = D + i*nl*8 */
    mov  %r11, %rax
    imul %r15, %rax
    shl  $3, %rax
    add  %r14, %rax
    mov  %rax, %r12

    /* tmp row base: r8 = tmp + i*nj*8 */
    mov  %r11, %rax
    imul %rbx, %rax
    shl  $3, %rax
    add  (%rsp), %rax
    mov  %rax, %r8

    /* scale D row by beta (vector part) */
    mov  %r12, %rdx
    mov  %r15, %rax
    shr  $2, %rax
    test %rax, %rax
    jz   .Lp2bt
.Lp2bv:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add  $32, %rdx
    dec  %rax
    jnz  .Lp2bv
.Lp2bt:
    /* scale D row by beta (scalar tail, nl&3 elements) */
    mov  %r15, %rax
    and  $3, %rax
    test %rax, %rax
    jz   .Lp2i2
.Lp2btl:
    vmovsd (%rdx), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    add  $8, %rdx
    dec  %rax
    jnz  .Lp2btl

.Lp2i2:
    xor %esi, %esi            /* j = 0 */
.Lp2j:
    /* b = tmp[i][j], broadcast */
    vmovsd (%r8), %xmm5
    vbroadcastsd %xmm5, %ymm1

    /* C row pointer: rdi = C + j*nl*8 */
    mov  %rsi, %rax
    imul %r15, %rax
    shl  $3, %rax
    add  %rbp, %rax
    mov  %rax, %rdi

    /* vector l loop: floor(nl/4) blocks */
    mov  %r12, %rdx
    mov  %r15, %rax
    shr  $2, %rax
    test %rax, %rax
    jz   .Lp2t
.Lp2v:
    vmovupd (%rdx), %ymm0
    vfmadd231pd (%rdi), %ymm1, %ymm0
    vmovupd %ymm0, (%rdx)
    add  $32, %rdx
    add  $32, %rdi
    dec  %rax
    jnz  .Lp2v
.Lp2t:
    /* scalar tail: nl&3 elements */
    mov  %r15, %rax
    and  $3, %rax
    test %rax, %rax
    jz   .Lp2jn
.Lp2tl:
    vmovsd (%rdx), %xmm2
    vfmadd231sd (%rdi), %xmm1, %xmm2
    vmovsd %xmm2, (%rdx)
    add  $8, %rdx
    add  $8, %rdi
    dec  %rax
    jnz  .Lp2tl
.Lp2jn:
    add  $8, %r8
    inc  %rsi
    cmp  %rbx, %rsi
    jb   .Lp2j

    inc  %r11
    cmp  %r13, %r11
    jb   .Lp2i

    vzeroupper
    add  $8, %rsp             /* drop scratch slot */
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size mm2, .-mm2
