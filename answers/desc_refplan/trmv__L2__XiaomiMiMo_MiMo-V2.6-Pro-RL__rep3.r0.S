        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        # Arguments (System V):
        #   rdi = n, rsi = L, rdx = x, rcx = y
        # Only caller-saved registers are used; no stack frame is needed.

        xor     %r8, %r8              # i = 0

.Lrow:
        lea     1(%r8), %r10          # r10 = i + 1  (used length of the row)
        mov     %r10, %r11
        and     $-4, %r11             # r11 = (i+1) & ~3  (vector part length)
        xor     %r9, %r9              # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0   # 4-lane accumulator

        # --- vector part: columns 0 .. r11-1 (a multiple of 4) ---
.Lvec:
        cmp     %r11, %r9
        jge     .Lreduce
        vmovupd (%rsi, %r9, 8), %ymm1       # L[i][j..j+3]
        vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1  # * x[j..j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %r9
        jmp     .Lvec

        # --- horizontal reduction of the 4 partial sums ---
.Lreduce:
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0         # low 128 holds two sums
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0         # xmm0[0] = dot of the vector part

        # --- scalar remainder: columns r11 .. i ---
.Lsca:
        cmp     %r10, %r9
        jge     .Lstore
        vmovsd  (%rsi, %r9, 8), %xmm1
        vmulsd  (%rdx, %r9, 8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %r9
        jmp     .Lsca

.Lstore:
        vmovsd  %xmm0, (%rcx, %r8, 8)        # y[i] = sum
        lea     (%rsi, %rdi, 8), %rsi       # advance the row pointer by 8*n bytes
        inc     %r8
        cmp     %rdi, %r8
        jl      .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv
