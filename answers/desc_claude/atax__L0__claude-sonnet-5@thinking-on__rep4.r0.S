        .text
        .globl atax
        .type atax,@function
atax:
        # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        push    %rbx

        # zero y[0..n-1]
        xorpd   %xmm0, %xmm0
        xor     %rax, %rax
.zero_y:
        cmp     %rsi, %rax
        jge     .zero_y_done
        movsd   %xmm0, (%r8,%rax,8)
        inc     %rax
        jmp     .zero_y
.zero_y_done:

        xor     %r10, %r10        # i = 0
.outer:
        cmp     %rdi, %r10
        jge     .done

        # row pointer = A + i*n*8
        mov     %r10, %rax
        imul    %rsi, %rax        # rax = i*n
        lea     (%rdx,%rax,8), %r11

        xorpd   %xmm1, %xmm1      # sum = 0
        xor     %rbx, %rbx        # j = 0
.inner1:
        cmp     %rsi, %rbx
        jge     .inner1_done
        movsd   (%r11,%rbx,8), %xmm2
        movsd   (%rcx,%rbx,8), %xmm3
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm1
        inc     %rbx
        jmp     .inner1
.inner1_done:
        movsd   %xmm1, (%r9,%r10,8)   # tmp[i] = sum

        xor     %rbx, %rbx        # j = 0
.inner2:
        cmp     %rsi, %rbx
        jge     .inner2_done
        movsd   (%r11,%rbx,8), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   (%r8,%rbx,8), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%r8,%rbx,8)
        inc     %rbx
        jmp     .inner2
.inner2_done:

        inc     %r10
        jmp     .outer

.done:
        pop     %rbx
        ret
        .size atax,.-atax
