    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (row-major n x m)
    # rcx = s (m elements)
    # r8  = q (n elements)
    # r9  = p (m elements)
    # 8(%rsp) = r (n elements)

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments in callee-saved registers
    mov     %rdi, %rbx              # m
    mov     %rsi, %r12              # n
    mov     %rdx, %r13              # A
    mov     %rcx, %r14              # s
    mov     %r8,  %r15              # q
    mov     %r9,  %r8               # p (now in r8)
    mov     48(%rsp), %r9           # r pointer (after 5 pushes, offset 40+8=48)

    # Step 1: Clear s (m elements)
    xor     %eax, %eax              # j = 0
    mov     %rbx, %rcx
    and     $-4, %rcx               # rcx = m & ~3
    vxorps  %ymm0, %ymm0, %ymm0
clear_vec:
    cmp     %rcx, %rax
    jge     clear_scalar_start
    vmovupd %ymm0, (%r14, %rax, 8)
    add     $4, %rax
    jmp     clear_vec

clear_scalar_start:
    # Scalar clear for remainder if any
clear_scalar:
    cmp     %rbx, %rax
    jge     clear_done
    movq    $0, (%r14, %rax, 8)
    inc     %rax
    jmp     clear_scalar
clear_done:

    # Step 2: Main loop over rows
    xor     %r11d, %r11d            # i = 0
    mov     %r13, %rdx              # row pointer = A
row_loop:
    cmp     %r12, %r11              # if i >= n, done
    jge     done

    # Clear dot product accumulator ymm2
    vxorps  %ymm2, %ymm2, %ymm2
    # Broadcast r[i] into ymm3
    vbroadcastsd (%r9, %r11, 8), %ymm3

    # Vector part: j from 0 to m & ~3
    xor     %eax, %eax              # j = 0
    mov     %rbx, %rcx
    and     $-4, %rcx               # rcx = m & ~3
vec_loop:
    cmp     %rcx, %rax
    jge     vec_done
    vmovupd (%rdx, %rax, 8), %ymm4       # A[i][j..j+3]
    vmovupd (%r8, %rax, 8), %ymm5        # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5          # A*p
    vaddpd  %ymm5, %ymm2, %ymm2          # accumulate dot
    # s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm5          # A * r[i]
    vmovupd (%r14, %rax, 8), %ymm6       # s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14, %rax, 8)
    add     $4, %rax
    jmp     vec_loop
vec_done:

    # Reduce ymm2 (4 doubles) to scalar sum
    vhaddpd %ymm2, %ymm2, %ymm2         # [a+b, c+d, a+b, c+d] in lanes 0,1,2,3
    vperm2f128 $1, %ymm2, %ymm2, %ymm7   # move high 128 to low
    vaddpd  %ymm7, %ymm2, %ymm2          # add high to low
    # Now the sum is in both low 64-bit lanes of xmm2 (lanes 0 and 1)
    # Extract the scalar sum
    vmovapd %xmm2, %xmm8                # xmm8 = low 128 bits
    # Add the two doubles in xmm8 (lanes 0 and 1)
    vshufpd $0x01, %xmm8, %xmm8, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    # Scalar sum is now in lower 64 bits of xmm8
    vmovsd  %xmm8, (%r15, %r11, 8)       # store to q[i]

    # Scalar tail: j from rcx (m & ~3) to m-1
    mov     %rcx, %rax
scalar_loop:
    cmp     %rbx, %rax
    jge     row_done
    vmovsd  (%rdx, %rax, 8), %xmm4       # A[i][j]
    vmovsd  (%r8, %rax, 8), %xmm5        # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5          # A*p
    vaddsd  %xmm5, %xmm8, %xmm8          # add to scalar sum (using xmm8 as running sum)
    vmovsd  (%r14, %rax, 8), %xmm6       # s[j]
    vmovsd  %xmm3, %xmm3, %xmm7          # move low 64 bits of xmm3 to xmm7
    vmulsd  %xmm7, %xmm4, %xmm5          # A * r[i]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14, %rax, 8)
    inc     %rax
    jmp     scalar_loop
row_done:
    # Advance pointers
    lea     (%rdx, %rbx, 8), %rdx        # A += m*8
    inc     %r11                         # i++
    jmp     row_loop

done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size bicg, .-bicg
