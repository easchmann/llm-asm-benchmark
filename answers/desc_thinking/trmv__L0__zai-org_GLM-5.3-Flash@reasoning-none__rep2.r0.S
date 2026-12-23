# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes:  for i in [0,n):  y[i] = sum_{j=0..i} L[i*n+j] * x[j]
# L is n x n row-major; only the lower triangle (j <= i) is read.
#
# System V AMD64 args:  rdi = n, rsi = L, rdx = x, rcx = y
# Uses AVX (VEX-encoded, includes 128-bit scalar ops); no AVX-512, no calls.

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        xor     %r8d, %r8d              # r8 = i = 0

.Lrow_loop:
        cmp     %rdi, %r8               # i vs n
        jge     .Ldone

        # r9 = L + i*n      (row start address)
        mov     %r8, %r11
        imul    %rdi, %r11              # r11 = i * n
        lea     (%rsi,%r11,8), %r9

        lea     1(%r8), %r10            # r10 = len = i + 1 (elements to process)

        xor     %eax, %eax              # rax = j = 0
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator #1
        vxorpd  %ymm4, %ymm4, %ymm4     # vector accumulator #2
        vxorps  %xmm3, %xmm3, %xmm3     # scalar accumulator for tail

        mov     %r10, %r11
        shr     $2, %r11                # r11 = number of 4-element chunks

        # ---- main loop: two 4-element chunks per iteration ----
.Lpair:
        cmp     $2, %r11
        jb      .Lsingle
        vmovupd (%r9,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0     # acc1 += L[j..j+3] * x[j..j+3]
        vmovupd 32(%r9,%rax,8), %ymm1
        vmovupd 32(%rdx,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4     # acc2 += L[j+4..j+7] * x[j+4..j+7]
        add     $8, %rax
        sub     $2, %r11
        jnz     .Lpair

        # ---- one leftover 4-element chunk (if number of chunks was odd) ----
.Lsingle:
        test    %r11, %r11
        jz      .Ltail
        vmovupd (%r9,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %rax

        # ---- scalar tail: 0..3 remaining elements ----
.Ltail:
        mov     %r10, %r11
        and     $3, %r11                # r11 = len % 4
        jz      .Lreduce
.Ltail_loop:
        vmovsd  (%r9,%rax,8), %xmm1     # L[i*n + j]
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3     # acc_tail += product
        inc     %rax
        dec     %r11
        jnz     .Ltail_loop

        # ---- reduce accumulators, store y[i] ----
.Lreduce:
        vaddpd  %ymm4, %ymm0, %ymm0     # combine the two vector accumulators
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # lane0 = s0+s2, lane1 = s1+s3
        vpermilpd $1, %xmm0, %xmm1      # swap lanes
        vaddsd  %xmm1, %xmm0, %xmm0     # full horizontal sum
        vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail accumulator
        vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = result

        inc     %r8
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
