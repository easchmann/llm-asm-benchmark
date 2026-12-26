.text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack (System V: 8(%rsp) at function entry)
    movq    8(%rsp), %r10          # r10 = r

    # Compute m4 = m & -4 (largest multiple of 4 <= m)
    movq    %rdi, %r11
    andq    $-4, %r11              # r11 = m4

    # Zero ymm0 for clearing s
    vxorpd  %ymm0, %ymm0, %ymm0

    # Clear s vector part (4 elements per iteration)
    xorq    %rax, %rax
clear_s_vec:
    cmpq    %rax, %r11
    jge     clear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     clear_s_vec

clear_s_scalar:
    cmpq    %rax, %rdi
    jge     clear_s_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     clear_s_scalar

clear_s_done:

    # Main loop over rows (n rows)
    # rsi = n, rdx = A, r10 = r, r8 = q, rcx = s, r9 = p, rdi = m, r11 = m4
test_row:
    testq   %rsi, %rsi
    jz      done_rows

    # Broadcast r[i] to ymm3
    vbroadcastsd (%r10), %ymm3

    # Zero ymm2 for dot product accumulator
    vxorpd  %ymm2, %ymm2, %ymm2

    # Zero column index
    xorq    %rax, %rax

vec_loop:
    cmpq    %rax, %r11
    jge     reduce_sum

    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4

    # Accumulate A * p into ymm2
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Accumulate A * r[i] into s
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     vec_loop

reduce_sum:
    # Horizontal reduction of ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    # Sum the two doubles in xmm2: xmm2[0] += xmm2[1]
    vmovhlps %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

scalar_loop:
    cmpq    %rax, %rdi
    jge     scalar_done

    # Load A[i][j]
    vmovsd  (%rdx,%rax,8), %xmm4

    # Accumulate A * p into xmm2 (low)
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # Accumulate A * r[i] into s[j]
    vmulsd  %xmm3, %xmm4, %xmm5    # xmm3 low = r[i]
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)

    incq    %rax
    jmp     scalar_loop

scalar_done:
    # Store dot product to q[i]
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    leaq    (%rdx,%rdi,8), %rdx    # A += m * 8
    addq    $8, %r10               # r += 8
    addq    $8, %r8                # q += 8
    decq    %rsi
    jmp     test_row

done_rows:
    vzeroupper
    ret

.size bicg, .-bicg
