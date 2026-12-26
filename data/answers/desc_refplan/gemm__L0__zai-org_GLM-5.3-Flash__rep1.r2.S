# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V: rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta rcx=C r8=A r9=B
#
# Register usage:
#   rbx  = nj & -4 (end of the 4-wide vector part), callee-saved
#   rbp  = scalar column index (tail columns), callee-saved
#   rdi  = remaining rows of C
#   rcx  = current row of C, r8 = current row of A
#   r11  = k, r10 = row k of B, rax = vector column j
#   ymm5 = beta broadcast, ymm2 = broadcast of alpha * A[i][k]
#   xmm3/ymm3, xmm4/ymm4 = temporaries

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        push    %rbx
        push    %rbp

        vbroadcastsd    %xmm1, %ymm5        # beta in all 4 lanes (64-bit broadcast)
        mov     %rsi, %rbx
        and     $-4, %rbx                   # nj & -4
        test    %rdi, %rdi
        jz      .Ldone

.Lrow:                                      # ---- row i of C ----
        # scale the row by beta: vector part
        xor     %eax, %eax
.Lscale_vec:
        cmp     %rbx, %rax
        jae     .Lscale_scal
        vmovupd (%rcx,%rax,8), %ymm3        # C[i][j..j+3]
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        add     $4, %rax
        jmp     .Lscale_vec
.Lscale_scal:
        # scale the row by beta: scalar tail
        mov     %rbx, %rbp
.Lscale_tail:
        cmp     %rsi, %rbp
        jae     .Lk_init
        vmulsd  (%rcx,%rbp,8), %xmm1, %xmm3 # beta * C[i][j]
        vmovsd  %xmm3, (%rcx,%rbp,8)
        inc     %rbp
        jmp     .Lscale_tail

.Lk_init:
        xor     %r11d, %r11d                # k = 0
        mov     %r9, %r10                   # r10 = &B[0][0]

.Lk_loop:
        cmp     %rdx, %r11
        jae     .Lk_end
        # s = alpha * A[i][k]
        vmulpd  (%r8,%r11,8), %xmm0, %xmm2
        vbroadcastsd    %xmm2, %ymm2        # s in all 4 lanes (64-bit broadcast)

        # vector part: C[i][j..j+3] += s * B[k][j..j+3]
        xor     %eax, %eax
.Lvec_loop:
        cmp     %rbx, %rax
        jae     .Lscal_loop
        vmulpd  (%r10,%rax,8), %ymm2, %ymm4 # s * B[k][j..j+3]
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm3 # + C[i][j..j+3]
        vmovupd %ymm3, (%rcx,%rax,8)
        add     $4, %rax
        jmp     .Lvec_loop

        # scalar tail
.Lscal_loop:
        mov     %rbx, %rbp
.Lscal:
        cmp     %rsi, %rbp
        jae     .Lk_next
        vmulsd  (%r10,%rbp,8), %xmm2, %xmm4 # s * B[k][j]
        vaddsd  (%rcx,%rbp,8), %xmm4, %xmm4 # + C[i][j]
        vmovsd  %xmm4, (%rcx,%rbp,8)
        inc     %rbp
        jmp     .Lscal

.Lk_next:
        lea     (%r10,%rsi,8), %r10         # next row of B
        inc     %r11
        jmp     .Lk_loop

.Lk_end:
        lea     (%rcx,%rsi,8), %rcx         # next row of C
        lea     (%r8,%rdx,8), %r8           # next row of A
        dec     %rdi
        jnz     .Lrow

.Ldone:
        pop     %rbp
        pop     %rbx
        vzeroupper
        ret
        .size   gemm, . - gemm
