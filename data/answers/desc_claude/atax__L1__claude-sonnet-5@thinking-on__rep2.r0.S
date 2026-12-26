    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments (SysV AMD64):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # ---- zero y[0..n-1] ----
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
zero_loop:
    cmp     %rsi, %rax
    jge     zero_done
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     zero_loop
zero_done:

    xor     %r11, %r11        # i = 0
    mov     %rdx, %r10        # row pointer = A + i*n (bytes)

outer_loop:
    cmp     %rdi, %r11
    jge     outer_done

    # ---- tmp[i] = sum_j A[i][j] * x[j] ----
    xorpd   %xmm1, %xmm1      # sum = 0
    xor     %rax, %rax        # j = 0
inner1:
    cmp     %rsi, %rax
    jge     inner1_done
    movsd   (%r10,%rax,8), %xmm2
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    inc     %rax
    jmp     inner1
inner1_done:
    movsd   %xmm1, (%r9,%r11,8)   # tmp[i] = sum

    # ---- y[j] += A[i][j] * tmp[i]  (sum is in xmm1) ----
    xor     %rax, %rax        # j = 0
inner2:
    cmp     %rsi, %rax
    jge     inner2_done
    movsd   (%r10,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r8,%rax,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rax,8)
    inc     %rax
    jmp     inner2
inner2_done:

    inc     %r11
    lea     (%r10,%rsi,8), %r10   # advance row pointer by n*8 bytes
    jmp     outer_loop

outer_done:
    ret

    .size atax, .-atax
