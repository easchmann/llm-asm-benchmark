/*  void mm2(long ni, long nj, long nk, long nl,
             double alpha, double beta,
             double *tmp, const double *A, const double *B,
             const double *C, double *D)

    Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    Phase 2: D[i][l]  = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]

    AVX2 + FMA, 4 doubles per vector, scalar tails for remainders.
    No AVX-512, no calls. */

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rax                    /* align stack + scratch slot (tmp base) */

    /* On entry: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
                 r8=tmp r9=A, stack: B at 64(%rsp), C at 72(%rsp),
                                     D at 80(%rsp)                    */
    mov  %rcx, %r15              /* nl                                     */
    mov  64(%rsp), %r12          /* B base                                 */
    mov  72(%rsp), %rbp          /* C base                                 */
    mov  %r8, (%rsp)             /* save tmp base in scratch slot          */
    mov  %rdi, %rax              /* save ni                                */
    vmovapd %xmm0, %xmm6         /* alpha                                  */
    vmovapd %xmm1, %xmm7         /* beta                                   */
    vxorpd  %ymm3, %ymm3, %ymm3  /* zero vector for tmp init               */

    mov  %rsi, %rbx
    shl  $3, %rbx                /* nj*8 : row stride of tmp/B             */
    mov  %rsi, %r10
    shr  $2, %r10                /* floor(nj/4) vector blocks              */
    mov  %rsi, %r11
    and  $3, %r11                /* nj&3 tail count                        */
    mov  %rdi, %r13              /* ni counter                             */
    /* r8 = tmp row ptr, r9 = A row ptr */

/* ---------------- Phase 1: tmp = alpha * (A*B) ---------------- */
.Lp1i:
    mov  %r12, %rdi              /* B row pointer, restarts at B           */

    /* zero the tmp row: vector part */
    mov  %r8, %r14
    mov  %r10, %rcx
    jrcxz .Lp1zt
.Lp1zv:
    vmovupd %ymm3, (%r14)
    add  $32, %r14
    dec  %rcx
    jnz  .Lp1zv
.Lp1zt:
    /* zero the tmp row: scalar tail */
    mov  %r11, %rcx
    jrcxz .Lp1k
.Lp1ztl:
    vmovsd %xmm3, (%r14)
    add  $8, %r14
    dec  %rcx
    jnz  .Lp1ztl

.Lp1k:
    /* a = alpha * A[i][k], broadcast */
    vmovsd (%r9), %xmm5
    vmulsd %xmm6, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm1
    add  $8, %r9                 /* next A element / row                   */

    /* vector j loop over floor(nj/4) blocks */
    mov  %r8, %r14
    mov  %r10, %rcx
    jrcxz .Lp1tc
.Lp1v:
    vmovupd (%r14), %ymm0
    vfmadd231pd (%rdi), %ymm1, %ymm0
    vmovupd %ymm0, (%r14)
    add  $32, %r14
    add  $32, %rdi
    dec  %rcx
    jnz  .Lp1v
.Lp1tc:
    /* scalar tail for nj&3 columns: tmp[j] += a * B[k][j] */
    mov  %r11, %rcx
    jrcxz .Lp1kn
.Lp1t:
    vmovsd (%r14), %xmm2
    vfmadd231sd (%rdi), %xmm1, %xmm2
    vmovsd %xmm2, (%r14)
    add  $8, %r14
    add  $8, %rdi
    dec  %rcx
    jnz  .Lp1t
.Lp1kn:
    dec  %rdx                    /* k counter                              */
    jnz  .Lp1k                   /* rdi already at B row k+1 (stride nj*8) */

    add  %rbx, %r8               /* next tmp row                           */
    dec  %r13
    jnz  .Lp1i

/* ---------------- Phase 2: D = beta*D + tmp*C ----------------- */
    mov  (%rsp), %r8             /* tmp base                               */
    mov  80(%rsp), %rbx          /* D row pointer                          */
    mov  %rsi, %r12              /* nj (for per-i reset of nj counter)     */
    mov  %r15, %r10
    shr  $2, %r10                /* floor(nl/4) vector blocks              */
    mov  %r15, %r11
    and  $3, %r11                /* nl&3 tail count                        */
    mov  %r15, %rdi
    shl  $3, %rdi                /* nl*8 row stride                        */
    mov  %rax, %r13              /* restore ni counter                     */
    vbroadcastsd %xmm7, %ymm4    /* beta broadcast                         */

.Lp2i:
    mov  %r12, %rsi              /* nj counter                             */
    mov  %rbp, %rdx              /* C row pointer restarts at C            */

    /* Step 1: scale D row by beta: vector part */
    mov  %rbx, %r14
    mov  %r10, %rcx
    jrcxz .Lp2bt
.Lp2bv:
    vmovupd (%r14), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    add  $32, %r14
    dec  %rcx
    jnz  .Lp2bv
.Lp2bt:
    /* Step 1: scalar tail */
    mov  %r11, %rcx
    jrcxz .Lp2j
.Lp2btl:
    vmovsd (%r14), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)
    add  $8, %r14
    dec  %rcx
    jnz  .Lp2btl

.Lp2j:
    /* b = tmp[i][j], broadcast */
    vmovsd (%r8), %xmm5
    vbroadcastsd %xmm5, %ymm1

    /* vector l loop over floor(nl/4) blocks */
    mov  %rbx, %r14              /* D row base again                       */
    mov  %r10, %rcx
    jrcxz .Lp2tc
.Lp2v:
    vmovupd (%r14), %ymm0
    vfmadd231pd (%rdx), %ymm1, %ymm0
    vmovupd %ymm0, (%r14)
    add  $32, %r14
    add  $32, %rdx
    dec  %rcx
    jnz  .Lp2v
.Lp2tc:
    /* scalar tail for nl&3 columns: D[l] += b * C[j][l] */
    mov  %r11, %rcx
    jrcxz .Lp2jn
.Lp2t:
    vmovsd (%r14), %xmm2
    vfmadd231sd (%rdx), %xmm1, %xmm2
    vmovsd %xmm2, (%r14)
    add  $8, %r14
    add  $8, %rdx
    dec  %rcx
    jnz  .Lp2t
.Lp2jn:
    /* vector+tail advances already walked the full C row (nl*8 bytes):
       rdx is now at the base of C row j+1; advance tmp and j counter   */
    add  $8, %r8
    dec  %rsi
    jnz  .Lp2j

    add  %rdi, %rbx              /* next D row                             */
    dec  %r13
    jnz  .Lp2i

    add  $8, %rsp                /* drop scratch slot                      */
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size mm2, .-mm2
