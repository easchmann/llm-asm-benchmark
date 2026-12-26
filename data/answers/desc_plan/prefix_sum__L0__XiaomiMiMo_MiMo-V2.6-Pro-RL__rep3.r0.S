        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

        .p2align 4
prefix_sum:
        movq    %rdi, %rcx              # rcx = n
        shrq    $2, %rcx                # rcx = nb = n >> 2  (number of 4-lane blocks)
        andl    $3, %edi                # edi = r  = n & 3   (tail count 0..3)

        vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 0 (source for zeroing shifted-in lanes)
        vpxor   %xmm7, %xmm7, %xmm7     # S = 0 (running total lives in low qword of xmm7)

        testq   %rcx, %rcx
        je      .Ltail                  # n < 4: only the tail runs

        .p2align 4
.Lvloop:
        # ---- one block: a[i..i+3] -> out[i..i+3], i = 4k ----
        vmovdqu         (%rsi), %ymm1           # V = [x0,x1,x2,x3]
        vpermq          $0x93, %ymm1, %ymm2     # rotate right one qword: [x3,x0,x1,x2]
        vpblendd        $0xFC, %ymm2, %ymm0, %ymm2
                                                # zero lane 0 -> s1(V) = [0,x0,x1,x2]
        vpaddq          %ymm2, %ymm1, %ymm4     # P1 = [x0, x0+x1, x1+x2, x2+x3]
        vperm2i128      $0x08, %ymm4, %ymm4, %ymm3
                                                # s2(P1) = [0,0,x0,x0+x1]
        vpaddq          %ymm3, %ymm4, %ymm4     # P  = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
        vpbroadcastq    %xmm7, %ymm5            # [S,S,S,S]
        vpaddq          %ymm5, %ymm4, %ymm4     # out[i..i+3]
        vmovdqu         %ymm4, (%rdx)           # store exactly 4 longs (in bounds)
        vextracti128    $1, %ymm4, %xmm6        # xmm6 = [out[i+2], out[i+3]]
        vpshufd         $0xEE, %xmm6, %xmm7     # S = out[i+3]
        addq            $32, %rsi               # advance a   by 4 longs
        addq            $32, %rdx               # advance out by 4 longs
        decq            %rcx
        jne     .Lvloop

        # ---- scalar tail: exactly r = n & 3 elements ----
.Ltail:
        vmovq   %xmm7, %r9              # r9 = S = sum of the first 4*nb elements
        testl   %edi, %edi
        je      .Ldone

        .p2align 4
.Ltloop:
        movq    (%rsi), %rax            # a[i]
        addq    %rax, %r9               # S += a[i]
        movq    %r9, (%rdx)             # out[i] = S
        addq    $8, %rsi
        addq    $8, %rdx
        decl    %edi
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
