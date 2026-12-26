    .text
    .globl gemver
    .type gemver,@function
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Integer/pointer args
    mov     %rdi, %r12        # n
    mov     %rsi, %r13        # A
    mov     %rdx, %r14        # u1
    mov     %rcx, %r15        # v1
    mov     %r8,  %rbx        # u2
    mov     %r9,  %rbp        # v2
    mov     56(%rsp), %r10    # w
    mov     64(%rsp), %r11    # x
    mov     72(%rsp), %r9     # y
    mov     80(%rsp), %r8     # z

    # broadcast alpha/beta into ymm14/ymm15 (kept for the whole function)
    vbroadcastsd %xmm0, %ymm14   # alpha
    vbroadcastsd %xmm1, %ymm15   # beta

    #######################################################################
    # Loop 1: for i: for j: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    #######################################################################
    mov     %r12, %rax
    shl     $3, %rax          # rax = n*8 (row stride in bytes)
    xor     %rdi, %rdi        # i = 0
    mov     %r13, %rsi        # rowA = A
L1_outer:
    cmp     %r12, %rdi
    jge     L1_done

    vbroadcastsd (%r14,%rdi,8), %ymm0   # u1[i]
    vbroadcastsd (%rbx,%rdi,8), %ymm1   # u2[i]

    xor     %rdx, %rdx
    mov     %r12, %rcx
    and     $-4, %rcx
L1_vec:
    cmp     %rcx, %rdx
    jge     L1_tail
    vmovupd (%r15,%rdx,8), %ymm2        # v1[j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm3        # v2[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rsi,%rdx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)
    add     $4, %rdx
    jmp     L1_vec
L1_tail:
    cmp     %r12, %rdx
    jge     L1_tail_done
    vmovsd  (%r15,%rdx,8), %xmm2
    vmovsd  (%rbp,%rdx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%rsi,%rdx,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rdx,8)
    inc     %rdx
    jmp     L1_tail
L1_tail_done:
    add     %rax, %rsi
    inc     %rdi
    jmp     L1_outer
L1_done:

    #######################################################################
    # Loop 2: for i: for j: x[i] += beta*A[j*n+i]*y[j]
    # reordered (j outer, i inner) for contiguous vector access
    #######################################################################
    mov     %r12, %rax
    shl     $3, %rax
    xor     %rdx, %rdx        # j = 0
    mov     %r13, %rsi        # rowA = A + j*n
L2_outer:
    cmp     %r12, %rdx
    jge     L2_done

    vmovsd  (%r9,%rdx,8), %xmm0      # y[j]
    vmulsd  %xmm15, %xmm0, %xmm0     # beta*y[j]
    vbroadcastsd %xmm0, %ymm0

    xor     %rcx, %rcx        # i = 0
    mov     %r12, %rdi
    and     $-4, %rdi
L2_vec:
    cmp     %rdi, %rcx
    jge     L2_tail
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    add     $4, %rcx
    jmp     L2_vec
L2_tail:
    cmp     %r12, %rcx
    jge     L2_tail_done
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rcx,8)
    inc     %rcx
    jmp     L2_tail
L2_tail_done:
    add     %rax, %rsi
    inc     %rdx
    jmp     L2_outer
L2_done:

    #######################################################################
    # Loop 3: x[i] += z[i]
    #######################################################################
    xor     %rdx, %rdx
    mov     %r12, %rcx
    and     $-4, %rcx
L3_vec:
    cmp     %rcx, %rdx
    jge     L3_tail
    vmovupd (%r11,%rdx,8), %ymm0
    vmovupd (%r8,%rdx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdx,8)
    add     $4, %rdx
    jmp     L3_vec
L3_tail:
    cmp     %r12, %rdx
    jge     L3_done
    vmovsd  (%r11,%rdx,8), %xmm0
    vmovsd  (%r8,%rdx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rdx,8)
    inc     %rdx
    jmp     L3_tail
L3_done:

    #######################################################################
    # Loop 4: for i: for j: w[i] += alpha*A[i*n+j]*x[j]
    #######################################################################
    mov     %r12, %rax
    shl     $3, %rax
    xor     %rdi, %rdi        # i = 0
    mov     %r13, %rsi        # rowA = A
L4_outer:
    cmp     %r12, %rdi
    jge     L4_done

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator
    xor     %rdx, %rdx
    mov     %r12, %rcx
    and     $-4, %rcx
L4_vec:
    cmp     %rcx, %rdx
    jge     L4_vec_done
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rdx
    jmp     L4_vec
L4_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
L4_tail:
    cmp     %r12, %rdx
    jge     L4_tail_done
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rdx
    jmp     L4_tail
L4_tail_done:
    vmulsd  %xmm14, %xmm0, %xmm0     # *= alpha
    vmovsd  (%r10,%rdi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdi,8)
    add     %rax, %rsi
    inc     %rdi
    jmp     L4_outer
L4_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
