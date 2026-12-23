    .text
    .globl mm3
    .type mm3,@function
mm3:
    # Integer argument registers on entry:
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack arguments (before any push), relative to entry rsp:
    #   [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # After 6 pushes (48 bytes), the stack arguments are now at rsp+56 .. rsp+96
    movq 56(%rsp), %rbx    # A
    movq 64(%rsp), %rbp    # B
    movq 72(%rsp), %r12    # F
    movq 80(%rsp), %r13    # C
    movq 88(%rsp), %r14    # D
    movq 96(%rsp), %r15    # G

    sub $16, %rsp
    # local slots: 0(%rsp) = outer index, 8(%rsp) = middle index

    # Persistent register map for the whole function:
    #   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    #   rbx=A  rbp=B  r12=F  r13=C  r14=D  r15=G
    # Scratch: rax, r10, r11, xmm0, xmm1, xmm2

    # ================= Phase 1: E = A * B =================
    movq $0, 0(%rsp)
.Lp1_i:
    movq 0(%rsp), %rax
    cmp %rdi, %rax
    jge .Lp1_i_end

    movq $0, 8(%rsp)
.Lp1_j:
    movq 8(%rsp), %rax
    cmp %rsi, %rax
    jge .Lp1_j_end

    movq 0(%rsp), %rax
    imulq %rdx, %rax
    leaq (%rbx,%rax,8), %r10     # addr into A, row i
    movq 8(%rsp), %rax
    leaq (%rbp,%rax,8), %r11     # addr into B, column j

    xorq %rax, %rax
    xorpd %xmm0, %xmm0
.Lp1_k:
    cmp %rdx, %rax
    jge .Lp1_k_end
    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r10
    leaq (%r11,%rsi,8), %r11
    incq %rax
    jmp .Lp1_k
.Lp1_k_end:

    movq 0(%rsp), %rax
    imulq %rsi, %rax
    addq 8(%rsp), %rax
    movsd %xmm0, (%r9,%rax,8)

    movq 8(%rsp), %rax
    incq %rax
    movq %rax, 8(%rsp)
    jmp .Lp1_j
.Lp1_j_end:

    movq 0(%rsp), %rax
    incq %rax
    movq %rax, 0(%rsp)
    jmp .Lp1_i
.Lp1_i_end:

    # ================= Phase 2: F = C * D =================
    movq $0, 0(%rsp)
.Lp2_j:
    movq 0(%rsp), %rax
    cmp %rsi, %rax
    jge .Lp2_j_end

    movq $0, 8(%rsp)
.Lp2_l:
    movq 8(%rsp), %rax
    cmp %rcx, %rax
    jge .Lp2_l_end

    movq 0(%rsp), %rax
    imulq %r8, %rax
    leaq (%r13,%rax,8), %r10     # addr into C, row j
    movq 8(%rsp), %rax
    leaq (%r14,%rax,8), %r11     # addr into D, column l

    xorq %rax, %rax
    xorpd %xmm0, %xmm0
.Lp2_m:
    cmp %r8, %rax
    jge .Lp2_m_end
    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r10
    leaq (%r11,%rcx,8), %r11
    incq %rax
    jmp .Lp2_m
.Lp2_m_end:

    movq 0(%rsp), %rax
    imulq %rcx, %rax
    addq 8(%rsp), %rax
    movsd %xmm0, (%r12,%rax,8)

    movq 8(%rsp), %rax
    incq %rax
    movq %rax, 8(%rsp)
    jmp .Lp2_l
.Lp2_l_end:

    movq 0(%rsp), %rax
    incq %rax
    movq %rax, 0(%rsp)
    jmp .Lp2_j
.Lp2_j_end:

    # ================= Phase 3: G = E * F =================
    movq $0, 0(%rsp)
.Lp3_i:
    movq 0(%rsp), %rax
    cmp %rdi, %rax
    jge .Lp3_i_end

    movq $0, 8(%rsp)
.Lp3_l:
    movq 8(%rsp), %rax
    cmp %rcx, %rax
    jge .Lp3_l_end

    movq 0(%rsp), %rax
    imulq %rsi, %rax
    leaq (%r9,%rax,8), %r10      # addr into E, row i
    movq 8(%rsp), %rax
    leaq (%r12,%rax,8), %r11     # addr into F, column l

    xorq %rax, %rax
    xorpd %xmm0, %xmm0
.Lp3_j:
    cmp %rsi, %rax
    jge .Lp3_j_end
    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r10
    leaq (%r11,%rcx,8), %r11
    incq %rax
    jmp .Lp3_j
.Lp3_j_end:

    movq 0(%rsp), %rax
    imulq %rcx, %rax
    addq 8(%rsp), %rax
    movsd %xmm0, (%r15,%rax,8)

    movq 8(%rsp), %rax
    incq %rax
    movq %rax, 8(%rsp)
    jmp .Lp3_l
.Lp3_l_end:

    movq 0(%rsp), %rax
    incq %rax
    movq %rax, 0(%rsp)
    jmp .Lp3_i
.Lp3_i_end:

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3
