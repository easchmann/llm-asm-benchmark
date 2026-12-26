        .section .rodata
        .align 8
abs_mask:
        .quad   0x7fffffffffffffff
        .align 8
min_denom:
        .double 1e-99
        .align 8
c_0_85:
        .double 0.85
        .align 8
c_10:
        .double 10.0
        .align 8
c_0:
        .double 0.0
        .align 8
c_1:
        .double 1.0
        .align 8
c_0_75:
        .double 0.75
        .align 8
c_2:
        .double 2.0

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        # rdi = n, rsi = q, rdx = flat
        testq   %rdi, %rdi
        jle     .Lni_done

        movq    %rdx, %r9          # r9 = flat pointer, advances by 8 each iter
        leaq    112(%rsi), %r8     # r8 = base pointer of cell 0 = q + 2*56
        xorq    %rcx, %rcx         # rcx = i

.Lni_loop:
        cmpq    %rdi, %rcx
        jge     .Lni_done

        # load pressures
        movsd   -80(%r8), %xmm0    # p(i-2)
        movsd   144(%r8), %xmm1    # p(i+2)
        movsd   -24(%r8), %xmm2    # p(i-1)
        movsd   88(%r8), %xmm3     # p(i+1)

        # d = |p(i+1) - p(i-1)|
        subsd   %xmm2, %xmm3
        movsd   abs_mask(%rip), %xmm4
        andpd   %xmm4, %xmm3        # xmm3 = d

        # denomRaw = |p(i+2) - p(i-2)|
        subsd   %xmm0, %xmm1
        andpd   %xmm4, %xmm1        # xmm1 = denomRaw

        # denom = max(denomRaw, 1e-99)
        movsd   min_denom(%rip), %xmm5
        maxsd   %xmm5, %xmm1        # xmm1 = denom

        # b = d / denom
        movsd   %xmm3, %xmm6
        divsd   %xmm1, %xmm6        # xmm6 = b

        # z = d / (gamma_i * p_i)
        movsd   32(%r8), %xmm0      # p_i
        movsd   40(%r8), %xmm1      # gamma_i
        mulsd   %xmm0, %xmm1        # xmm1 = gamma_i * p_i
        movsd   %xmm3, %xmm7
        divsd   %xmm1, %xmm7        # xmm7 = z

        # t1 = clamp((0.85 - b)*10, 0, 1)
        movsd   c_0_85(%rip), %xmm0
        subsd   %xmm6, %xmm0
        mulsd   c_10(%rip), %xmm0
        movsd   c_0(%rip), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   c_1(%rip), %xmm1
        minsd   %xmm1, %xmm0        # xmm0 = t1

        # t2 = min((0.75 - z)*2, 1)
        movsd   c_0_75(%rip), %xmm2
        subsd   %xmm7, %xmm2
        mulsd   c_2(%rip), %xmm2
        minsd   %xmm1, %xmm2        # xmm1 still holds 1.0, xmm2 = t2

        # result = max(t1, t2), then cap at 1
        maxsd   %xmm2, %xmm0
        minsd   %xmm1, %xmm0        # xmm0 = result

        # condition: vx(i+1) < vx(i) ?
        movsd   8(%r8), %xmm2       # vx_i
        movsd   64(%r8), %xmm3      # vx_ip1
        comisd  %xmm2, %xmm3        # compare vx_ip1 to vx_i
        jb      .Lni_store

        movsd   c_1(%rip), %xmm0    # else flat[i] = 1.0

.Lni_store:
        movsd   %xmm0, (%r9)

        addq    $56, %r8
        addq    $8, %r9
        incq    %rcx
        jmp     .Lni_loop

.Lni_done:
        ret
        .size   ni_flattening, .-ni_flattening
