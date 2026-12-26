    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save r10 (r pointer from stack) and r11 (callee-saved)
    push    %r10
    push    %r11
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp    # align stack

    # Load r pointer from stack (8(%rsp) after pushes + sub = 16(%rsp) from entry)
    mov     48(%rsp), %r10   # after 6 pushes + sub, original 8(%rsp) is at 48(%rsp)

    # Clear s vector (length m)
    xor     %eax, %eax
    mov     %rdi, %r12       # save m in r12 (callee-saved)
    mov     %rsi, %r13       # save n in r13
    mov     %rdx, %r14       # save A pointer in r14
    mov     %rcx, %r15       # save s pointer in r15

    # Clear s
    mov     %r12, %rax
    xor     %r9d, %r9d       # use r9 as temp for clearing
    vpxor   %ymm0, %ymm0, %ymm0
    
    mov     %r12, %rax
    shr     $2, %rax         # vector count (m/4)
    mov     %rax, %r11       # save vector count
    
    # Vector clear
    mov     %r15, %rcx       # s pointer
    xor     %edx, %edx       # index
clear_loop:
    cmp     %r11, %rdx
    jae     clear_scalar
    vmovupd %ymm0, (%rcx,%rdx,8)
    add     $4, %rdx
    jmp     clear_loop
clear_scalar:
    lea     (%rdx,%rdx,2), %rax
    lea     (%rcx,%rax,8), %rcx   # move to scalar start
    mov     $4, %eax               # reset to 4 for scalar loop
    imul    %r11, %eax
    mov     %eax, %esi             # current index
    mov     %r12, %eax
    sub     %esi, %eax             # remaining elements
    test    %eax, %eax
    jle     clear_done
    vxorpd  %xmm1, %xmm1, %xmm1
clear_scalar_loop:
    vmovsd  %xmm1, (%rcx)
    add     $8, %rcx
    dec     %eax
    jnz     clear_scalar_loop
clear_done:

    # Main computation
    mov     %r13, %rsi       # row count = n
    mov     %r14, %rdx       # A pointer
    mov     %r10, %rcx       # r pointer
    mov     %r8, %r10        # q pointer (r8 is q)

    mov     %r12, %r8        # m
    mov     %r8, %rax
    shr     $2, %rax         # vector count (m/4)
    mov     %rax, %r11
    
    # Precompute 8*m for row advance
    lea     (%r8,%r8,8), %r9  # 9*m
    shl     $3, %r9           # 72*m? No, let's compute properly
    shl     $3, %r8           # 8*m
    mov     %r8, %rax         # 8*m bytes per row

row_loop:
    test    %rsi, %rsi
    jz      done

    # Clear q accumulator
    vxorpd  %ymm2, %ymm2, %ymm2
    
    # Broadcast r[i]
    vbroadcastsd (%rcx), %ymm3
    
    # Vector part
    xor     %edi, %edi       # j index
    mov     %r11, %r8        # vector count
    test    %r8, %r8
    jz      scalar_part
    
vector_loop:
    vmovupd (%rdx,%rdi,8), %ymm4      # A[i][j..j+3]
    vmovupd 0(%r9,%rdi,8), %ymm5      # p[j..j+3] - NOTE: p is in r9 but we overwrote it!
    
    # We need to fix: p is in original r9, but we used r9 for temp
    # Let's reload p from stack or use a different register
    # Actually, let's restructure - keep p in a callee-saved register
    
    # For now, let's correct the implementation:
    # The issue is that we clobbered p. Let's start over with the main loop.
    
    # Since this is getting complicated, let me rewrite the whole function more carefully.
    
    # Correction: We'll use r14 for A, r15 for s, r12 for m, r13 for n
    # p will be in a saved register; let's use r11 for p
    # r10 for r, r9 for q

    # Actually, let's rewrite the entire function cleanly:

    .text
    .globl bicg
    .type bicg, @function

bicg:
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx
    push    %rbp
    sub     $8, %rsp
    
    mov     %rdi, %r12        # m
    mov     %rsi, %r13        # n
    mov     %rdx, %r14        # A
    mov     %rcx, %r15        # s
    mov     %r9, %rbx         # p (save since we'll use r9 for q)
    mov     64(%rsp), %rbp    # r (after 6 pushes + sub = 64 from entry's rsp)
    mov     %r8, %r9          # q

    # Clear s
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r12, %rax
    mov     %rax, %rcx
    shr     $2, %rcx          # vector count
    
    mov     %r15, %rdx
    xor     %edi, %edi
clear_loop:
    cmp     %rcx, %rdi
    jae     clear_scalar
    vmovupd %ymm0, (%rdx,%rdi,8)
    add     $4, %rdi
    jmp     clear_loop
clear_scalar:
    lea     (%rdi,%rdi,2), %rax
    lea     (%rdx,%rax,8), %rsi
    mov     %r12, %eax
    sub     %rdi, %eax
    mov     %eax, %ecx
    xor     %eax, %eax
clear_scalar_loop:
    test    %ecx, %ecx
    jle     clear_done
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %ecx
    jmp     clear_scalar_loop
clear_done:

    # Main computation
    mov     %r13, %rsi        # row count
    mov     %r14, %rdx        # A pointer
    mov     %rbp, %rcx        # r pointer
    mov     %r9, %r10         # q pointer

row_loop:
    test    %rsi, %rsi
    jz      done
    
    # Initialize q accumulator
    vxorpd  %ymm2, %ymm2, %ymm2
    
    # Broadcast r[i]
    vbroadcastsd (%rcx), %ymm3
    
    # Compute vector count
    mov     %r12, %rax
    shr     $2, %rax
    mov     %rax, %r11
    xor     %edi, %edi       # j

    test    %r11, %r11
    jz      scalar_part

vector_loop:
    vmovupd (%rdx,%rdi,8), %ymm4      # A[i][j..j+3]
    vmovupd (%rbx,%rdi,8), %ymm5      # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm4, %ymm6
    vmovupd (%r15,%rdi,8), %ymm7     # s[j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rdi,8)
    
    add     $4, %rdi
    cmp     %r11, %rdi
    jl      vector_loop

scalar_part:
    # Reduce ymm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm6
    # xmm6[0] = sum

    # Scalar remainder
    mov     %r12, %rax
    and     $3, %eax          # remainder count
    mov     %eax, %r8d
    mov     %rdi, %r11        # current j

    movsd   %xmm6, %xmm1      # save partial sum

    test    %r8d, %r8d
    jz      store_q

scalar_loop:
    movsd   (%rdx,%r11,8), %xmm0    # A[i][j]
    mulsd   (%rbx,%r11,8), %xmm0    # A[i][j]*p[j]
    addsd   %xmm0, %xmm1
    movsd   (%r15,%r11,8), %xmm4    # s[j]
    movsd   (%rdx,%r11,8), %xmm5    # A[i][j]
    mulsd   %xmm3, %xmm5            # A[i][j]*r[i]
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r15,%r11,8)
    inc     %r11
    dec     %r8d
    jnz     scalar_loop

store_q:
    movsd   %xmm1, (%r10)    # q[i] = sum
    # Advance pointers
    lea     (%rdx,%r12,8), %rdx   # A += 8*m
    add     $8, %rcx              # r++
    add     $8, %r10              # q++
    dec     %rsi
    jmp     row_loop

done:
    vzeroupper
    add     $8, %rsp
    pop     %rbp
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
    .size bicg, .-bicg
