        .text
        .globl  trmv
        .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n   rsi = L   rdx = x   rcx = y
#
# Row i uses only L[i][0..i]; the vectorised part covers j = 0 .. ((i+1)&~3)-1,
# the scalar tail covers the remaining columns, so nothing above the
# diagonal is ever read.

trmv:
        test    %rdi, %rdi
        jle     .Ldone                    # defensive: n >= 1 is guaranteed
        xor     %r8, %r8                  # i = 0

        .p2align 4
.Lrow_loop:
        cmp     %rdi, %r8                 # while (i < n)
        jge     .Ldone

        lea     1(%r8), %r10              # r10 = i+1  = number of used columns
        mov     %r10, %r11
        and     $-4, %r11                 # r11 = (i+1) & ~3 = length of vector part

        vxorpd  %ymm0, %ymm0, %ymm0       # acc = 0.0
        xor     %r9, %r9                  # j = 0

        test    %r11, %r11                # nothing to vectorise?
        jz      .Lreduce                  # (acc is 0, its element 0 is the total)

        .p2align 4
.Lvec_loop:
        vmovupd (%rsi, %r9, 8), %ymm1     # L[i][j .. j+3]
        vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %r9
        cmp     %r11, %r9
        jl      .Lvec_loop

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1     # fold the 256-bit accumulator
        vaddpd  %xmm1, %xmm0, %xmm0       # xmm0[0]=a0+a2, xmm0[1]=a1+a3
        vpermilpd $1, %xmm0, %xmm1        # swap the two lanes
        vaddpd  %xmm1, %xmm0, %xmm0       # xmm0[0] = total

.Lscalar_loop:
        cmp     %r10, %r9                 # while (j <= i)
        jge     .Lstore
        vmovsd  (%rsi, %r9, 8), %xmm1     # L[i][j]
        vmulsd  (%rdx, %r9, 8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %r9
        jmp     .Lscalar_loop

.Lstore:
        vmovsd  %xmm0, (%rcx, %r8, 8)     # y[i] = sum
        lea     (%rsi, %rdi, 8), %rsi     # advance L to the next row (row stride = n)
        inc     %r8                       # ++i
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
