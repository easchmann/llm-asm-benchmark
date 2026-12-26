        .text
        .globl  cholesky
        .type   cholesky, @function

/* =====================================================================
   DOTP  b1, b2, cnt
       xmm0 <- sum_{k=0}^{cnt-1}  b1[k] * b2[k]     (IEEE doubles)

   inputs : b1, b2  = 64-bit base registers (double *)
            cnt     = 64-bit register, count >= 0
   clobbers: rax, r10, ymm0..ymm4   (cnt, b1, b2 preserved)
   ===================================================================== */
        .macro  DOTP b1, b2, cnt
        vxorpd          %xmm1, %xmm1, %xmm1       /* acc0 */
        vxorpd          %xmm2, %xmm2, %xmm2       /* acc1 */
        xorl            %eax, %eax                /* k = 0 */
        mov             \cnt, %r10
        sub             $8, %r10                  /* r10 = cnt - 8 */
        jmp             20f
        .align          16
10:                                               /* 8 doubles / iter */
        vmovupd         (\b1,%rax,8), %ymm3
        vmovupd         32(\b1,%rax,8), %ymm4
        vmulpd          (\b2,%rax,8), %ymm3, %ymm3
        vmulpd          32(\b2,%rax,8), %ymm4, %ymm4
        vaddpd          %ymm3, %ymm1, %ymm1
        vaddpd          %ymm4, %ymm2, %ymm2
        add             $8, %rax
20:
        cmp             %r10, %rax                /* signed: k <= cnt-8 ? */
        jle             10b

        vaddpd          %ymm2, %ymm1, %ymm1
        add             $4, %r10                  /* r10 = cnt - 4 */
        cmp             %r10, %rax
        jg              30f
        vmovupd         (\b1,%rax,8), %ymm3       /* one 4-wide block  */
        vmulpd          (\b2,%rax,8), %ymm3, %ymm3
        vaddpd          %ymm3, %ymm1, %ymm1
        add             $4, %rax
30:
        vextractf128    $1, %ymm1, %xmm2          /* horizontal sum    */
        vaddpd          %xmm2, %xmm1, %xmm1
        vunpckhpd       %xmm1, %xmm1, %xmm2
        vaddsd          %xmm2, %xmm1, %xmm0
        jmp             50f
40:                                               /* scalar remainder  */
        vmovsd          (\b1,%rax,8), %xmm3
        vmulsd          (\b2,%rax,8), %xmm3, %xmm3
        vaddsd          %xmm3, %xmm0, %xmm0
        inc             %rax
50:
        cmp             \cnt, %rax
        jl              40b
        .endm

/* =====================================================================
   long cholesky(long n, double *A)
        rdi = n        rsi = A
   register map:
        rdi = n
        r8  = n*8          (row stride in bytes)
        r9  = j
        r11 = &A[j*n]      (row j)
        rcx = i
        rdx = &A[i*n]      (row i)
        xmm15 = d = sqrt(diagonal)
   ===================================================================== */
cholesky:
        mov             %rdi, %r8
        shl             $3, %r8                   /* row stride bytes  */
        xorl            %r9d, %r9d                /* j = 0             */
        mov             %rsi, %r11                /* row j pointer     */

.Lj_loop:
        cmp             %rdi, %r9
        jge             .Lsuccess

        /* d = A[j][j] - sum_{k<j} A[j][k]^2 */
        DOTP            %r11, %r11, %r9
        vmovsd          (%r11,%r9,8), %xmm5
        vsubsd          %xmm0, %xmm5, %xmm5

        /* if (!(d > 0.0)) return j+1;  (NaN -> fail) */
        vxorpd          %xmm6, %xmm6, %xmm6
        vucomisd        %xmm6, %xmm5
        jbe             .Lfail

        vsqrtsd         %xmm5, %xmm5, %xmm15      /* d = sqrt(d)       */
        vmovsd          %xmm15, (%r11,%r9,8)

        lea             1(%r9), %rcx              /* i = j+1           */
        lea             (%r11,%r8), %rdx          /* &A[i*n]           */

.Li_loop:
        cmp             %rdi, %rcx
        jge             .Li_done

        /* s = A[i][j] - sum_{k<j} A[i][k]*A[j][k] ;  A[i][j] = s/d */
        DOTP            %rdx, %r11, %r9
        vmovsd          (%rdx,%r9,8), %xmm5
        vsubsd          %xmm0, %xmm5, %xmm5
        vdivsd          %xmm15, %xmm5, %xmm5
        vmovsd          %xmm5, (%rdx,%r9,8)

        add             %r8, %rdx
        inc             %rcx
        jmp             .Li_loop

.Li_done:
        add             %r8, %r11
        inc             %r9
        jmp             .Lj_loop

.Lsuccess:
        xorl            %eax, %eax
        vzeroupper
        ret

.Lfail:
        lea             1(%r9), %rax
        vzeroupper
        ret

        .size   cholesky, .-cholesky
        .section        .note.GNU-stack,"",@progbits
