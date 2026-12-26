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
    # Scalar clear for remainder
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

    # Clear dot product accumulator using xmm2 (will use scalar version)
    vxorps  %xmm2, %xmm2, %xmm2
    # Load r[i]
    vmovsd  (%r9, %r11, 8), %xmm3   # xmm3 = r[i]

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
    vextractf128 $1, %ymm5, %xmm6        # high 128 bits
    vaddpd  %xmm5, %xmm6, %xmm7          # sum of two lanes
    vmovapd %xmm7, %xmm8                 # save for later
    vhaddpd %xmm8, %xmm8, %xmm8          # horizontal add
    vaddsd  %xmm8, %xmm2, %xmm2          # add to accumulator
    # Also add lower 128 bits of ymm5 to accumulator
    vaddsd  %xmm5, %xmm2, %xmm2         
    
    # s[j..j+3] += A * r[i] (broadcast r[i])
    vbroadcastsd %xmm3, %ymm6
    vmulpd  %ymm6, %ymm4, %ymm7          # A * r[i]
    vmovupd (%r14, %rax, 8), %ymm8       # s[j..j+3]
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%r14, %rax, 8)
    add     $4, %rax
    jmp     vec_loop
vec_done:

    # At this point xmm2 has the partial sum from vector part (lower 64 bits)
    # Scalar tail: handle j from rcx (m & ~3) to m-1
    mov     %rcx, %rax
scalar_loop:
    cmp     %rbx, %rax
    jge     row_done
    vmovsd  (%rdx, %rax, 8), %xmm4       # A[i][j]
    vmovsd  (%r8, %rax, 8), %xmm5        # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5          # A*p
    vaddsd  %xmm5, %xmm2, %xmm2          # accumulate dot
    vmovsd  (%r14, %rax, 8), %xmm6       # s[j]
    vmulsd  %xmm3, %xmm4, %xmm5          # A * r[i]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14, %rax, 8)
    inc     %rax
    jmp     scalar_loop
row_done:
    # Store q[i] = sum
    vmovsd  %xmm2, (%r15, %r11, 8)       # store to q[i]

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
