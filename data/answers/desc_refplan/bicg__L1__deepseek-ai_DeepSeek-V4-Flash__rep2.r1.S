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
    mov     8(%rsp), %r9            # r (since we pushed 5 regs, original return addr is at 8(%rsp) after pushes? Let's see: entry rsp, push rbp? We didn't push rbp. We pushed 5 regs, so r is at 8(%rsp) + 5*8 = 48(%rsp). But we'll handle it below.)
    # Actually, after pushes: rsp = entry_rsp - 40. Original return address is at entry_rsp. The 7th arg was at entry_rsp+8 before any pushes. After 5 pushes, it's at entry_rsp+8 = (rsp+40)+8 = rsp+48. So:
    mov     48(%rsp), %r9           # r pointer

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
    vhaddpd %ymm2, %ymm2, %ymm2         # [a+b, c+d, a+b, c+d]
    vperm2f128 $1, %ymm2, %ymm2, %ymm7   # [a+b, c+d, 0, 0]? Actually just the high 128
    vaddpd  %ymm7, %ymm2, %ymm2          # [ (a+b)+(c+d), ... ]
    vmovapd %xmm2, %xmm2                 # get lower 128
    # Now xmm2 has sum in low 64 bits, but also in high 64 bits? After vaddpd, the lower 128 contains the sum in both lanes? Actually the result of vaddpd ymm7+ymm2 gives a 256-bit vector, lower 128 has the sum in each lane? Let's just extract scalar:
    vmovsd  %xmm2, %xmm8                 # lower 64 bits
    vshufpd $0x01, %xmm2, %xmm2, %xmm9   # swap two doubles
    vaddsd  %xmm9, %xmm8, %xmm8          # sum of the two (should be same, but okay)
    vmovsd  %xmm8, (%r15, %r11, 8)       # store to q[i]

    # Scalar tail: j from rcx (m & ~3) to m-1
    mov     %rcx, %rax
scalar_loop:
    cmp     %rbx, %rax
    jge     row_done
    vmovsd  (%rdx, %rax, 8), %xmm4       # A[i][j]
    vmovsd  (%r8, %rax, 8), %xmm5        # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8          # add to scalar sum (using xmm8 as running sum)
    vmovsd  (%r14, %rax, 8), %xmm6       # s[j]
    vmulsd  %xmm3, %xmm4, %xmm5          # A*r[i]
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
