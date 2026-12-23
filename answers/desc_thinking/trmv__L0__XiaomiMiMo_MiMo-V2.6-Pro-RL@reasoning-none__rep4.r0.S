        .globl trmv
        .text
        .align 16
trmv:
        movq    %rdx, %rax              # x
        movq    %rcx, %rdx              # y

        xorl    %ecx, %ecx              # long i = 0
outer:
        cmpq    %rdi, %rcx              # i >= n ?
        jge     done

        leaq    (%rcx, %rcx, 2), %r10   # 3i
        leaq    (%rsi, %r10, 8), %r8    # r8 = &L[i][i]  ( = L + (3i)*8 )
        vzeroupper

        cplong  $64, %r8                          # align r8 to 64
        movq    %rcx, %r11                      # r11 = i
        incq    %r11
        vmovsd  %xmm0, [pcm_d_0]
        ...
