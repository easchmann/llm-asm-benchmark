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

    # Save arguments in callee-saved registers
    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # s
    mov     %r9, %rbx           # p
    mov     64(%rsp), %rbp      # r, located at 8(%rsp) originally
    mov     %r8, %r9            # q (r8 is q per SysV)

    # ---- Clear s (length m) ----
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r12, %rax
    shr     $2, %rax            # number of 4-element vector stores
    mov     %rax, %r11           # store vector count

    mov     %r15, %rdx          # s pointer
    xor     %edi, %edi
clear_loop:
    cmp     %r11, %rdi
    jae     clear_scalar
    vmovupd %ymm0, (%rdx,%rdi,8)
    add     $4, %rdi
    jmp     clear_loop

clear_scalar:
    lea     (%rdi,%rdi,2), %rax
    lea     (%rdx,%rax,8), %rsi   # s + 4*count
    mov     %r12, %eax
    sub     %edi, %eax            # m - 4*count = remainder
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

    # ---- Main computation ----
    mov     %r13, %rsi          # row count = n
    mov     %r14, %rdx          # A pointer
    mov     %rbp, %rcx          # r pointer
    mov     %r9, %r10           # q pointer

    mov     %r12, %rax
    shr     $2, %rax
    mov     %rax, %r11          # vector count = m/4

row_loop:
    test    %rsi, %rsi
    jz      done

    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%rcx), %ymm3  # r[i]

    xor     %edi, %edi          # j = 0
    mov     %r11, %r8
    test    %r8, %r8
    jz      scalar_part

vector_loop:
    vmovupd (%rdx,%rdi,8), %ymm4    # A[i][j..j+3]
    vmovupd (%rbx,%rdi,8), %ymm5    # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm4, %ymm6    # A[i][j..] * r[i]
    vmovupd (%r15,%rdi,8), %ymm7    # s[j..]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rdi,8)

    add     $4, %rdi
    cmp     %r11, %rdi
    jl      vector_loop

scalar_part:
    # Reduce q accumulator (ymm2) to scalar
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm1          # partial sum

    # Tail handling (m % 4)
    mov     %r12, %rax
    and     $3, %eax              # remainder count
    mov     %eax, %r8d
    mov     %rdi, %r11            # current j index

    test    %r8d, %r8d
    jz      store_q

scalar_loop:
    movsd   (%rdx,%r11,8), %xmm0    # A[i][j]
    mulsd   (%rbx,%r11,8), %xmm0    # * p[j]
    addsd   %xmm0, %xmm1            # accumulate

    movsd   (%r15,%r11,8), %xmm4    # s[j]
    movsd   (%rdx,%r11,8), %xmm5    # A[i][j]
    mulsd   %xmm3, %xmm5            # * r[i]
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r15,%r11,8)

    inc     %r11
    dec     %r8d
    jnz     scalar_loop

store_q:
    movsd   %xmm1, (%r10)           # q[i] = sum

    # Advance pointers
    lea     (%rdx,%r12,8), %rdx     # A += 8*m
    add     $8, %rcx                # r++
    add     $8, %r10                # q++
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
