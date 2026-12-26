#  -----------------------------------------------------------------
#  trmv -- y = L*x,  L is n x n lower triangular, row-major
#
#  void trmv(long n, const double *L, const double *x, double *y);
#
#  System V AMD64 ABI:   rdi = n, rsi = L, rdx = x, rcx = y
#
#  Only entries with j <= i are accessed, so the arbitrary junk that
#  lives in the strict upper triangle is never read.
#
#  Per row i we compute a dot product of a (i+1)-long prefix with x.
#  The dot product is evaluated with four 256-bit accumulators and a
#  scalar accumulator for the tail (1..15 remaining elements).
#  -----------------------------------------------------------------

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        mov     %rdi, %r10              # r10 = n
        shl     $3, %r10                # r10 = n*8 : distance between two rows
        mov     %rdi, %r9               # r9  = number of rows left
        xor     %r8d, %r8d              # r8  = i  (current row index)
        mov     %rsi, %r11              # r11 = &L[i][0]

        .p2align 4
.Lrow:
        mov     %r11, %rsi              # rsi = walk pointer inside row i
        mov     %rdx, %rax              # rax = walk pointer inside x
        lea     1(%r8), %rdi            # rdi = i+1 valid entries in this row

        vxorpd  %ymm0, %ymm0, %ymm0     # acc 0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc 1
        vxorpd  %ymm2, %ymm2, %ymm2     # acc 2
        vxorpd  %ymm3, %ymm3, %ymm3     # acc 3
        vxorpd  %xmm8, %xmm8, %xmm8     # scalar accumulator

        cmp     $16, %rdi
        jb      .Ltail8

        .p2align 4
.Lvec16:                                # --- 16 elements per iteration ---
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmovupd 64(%rsi),    %ymm6
        vmovupd 96(%rsi),    %ymm7
        vmulpd  (%rax),      %ymm4, %ymm4
        vmulpd  32(%rax),    %ymm5, %ymm5
        vmulpd  64(%rax),    %ymm6, %ymm6
        vmulpd  96(%rax),    %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $128, %rsi
        add     $128, %rax
        sub     $16, %rdi
        cmp     $16, %rdi
        jae     .Lvec16

.Ltail8:                                # --- 8 elements ---
        cmp     $8, %rdi
        jb      .Ltail4
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmulpd  (%rax),      %ymm4, %ymm4
        vmulpd  32(%rax),    %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $64, %rsi
        add     $64, %rax
        sub     $8, %rdi

.Ltail4:                                # --- 4 elements ---
        cmp     $4, %rdi
        jb      .Ltail1
        vmovupd (%rsi),      %ymm4
        vmulpd  (%rax),      %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        add     $32, %rsi
        add     $32, %rax
        sub     $4, %rdi

.Ltail1:                                # --- 1..3 elements, scalar ---
        test    %rdi, %rdi
        jz      .Lsum
.L1loop:
        vmovsd  (%rsi),      %xmm4
        vmulsd  (%rax),      %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        add     $8, %rsi
        add     $8, %rax
        dec     %rdi
        jnz     .L1loop

.Lsum:                                  # --- horizontal reduction ---
        vextractf128 $1, %ymm0, %xmm4
        vextractf128 $1, %ymm1, %xmm5
        vextractf128 $1, %ymm2, %xmm6
        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddpd  %xmm5, %xmm1, %xmm1
        vaddpd  %xmm6, %xmm2, %xmm2
        vaddpd  %xmm7, %xmm3, %xmm3
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [p0 p1] with 2 remaining lanes
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[0] = p1
        vaddsd  %xmm1, %xmm0, %xmm0     # p0 + p1
        vaddsd  %xmm8, %xmm0, %xmm0     # + scalar tail
        vmovsd  %xmm0, (%rcx)           # y[i] = ...

        add     $8, %rcx                # next output element
        add     %r10, %r11              # next row of L
        inc     %r8                     # ++i
        dec     %r9                     # --rows left
        jnz     .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
