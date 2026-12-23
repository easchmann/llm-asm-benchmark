    .text
    .globl mm3
    .type mm3, @function

# System V calling convention:
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Stack (at entry, before pushes): [rsp]=ret, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes (6*8=48, +8=56 total)

    # Now stack args are at:
    # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G

    # Save original parameters
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8, %rbx         # nm
    movq    %r9, %rbp         # E

    # Load stack arguments
    movq    56(%rsp), %rax    # A
    movq    64(%rsp), %rsi    # B
    movq    72(%rsp), %rdi    # F (output for C*D)
    movq    80(%rsp), %rdx    # C
    movq    88(%rsp), %rcx    # D
    movq    96(%rsp), %r8     # G

    # ============================================
    # Product 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # r12=ni, r14=nk, r13=nj, rbp=E, rax=A, rsi=B
    pushq   %rax              # save A
    pushq   %rsi              # save B
    pushq   %rdi              # save F
    pushq   %rdx              # save C
    pushq   %rcx              # save D
    pushq   %r8               # save G
    pushq   %rbx              # save nm
    pushq   %r15              # save nl
    pushq   %r13              # save nj
    pushq   %r14              # save nk

    movq    %r12, %rdi        # p = ni
    movq    %r13, %rsi        # q = nj
    movq    %r14, %rdx        # r = nk
    movq    %rbp, %rcx        # X = E
    movq    80(%rsp), %r8     # Y = A (after pushes, A is at 80)
    movq    88(%rsp), %r9     # Z = B (after pushes, B is at 88)
    call    product_loop

    popq    %r14
    popq    %r13
    popq    %r15
    popq    %rbx
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rdi
    popq    %rsi
    popq    %rax

    # ============================================
    # Product 2: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    pushq   %rax              # save A
    pushq   %rsi              # save B
    pushq   %rdi              # save F
    pushq   %rdx              # save C
    pushq   %rcx              # save D
    pushq   %r8               # save G
    pushq   %rbx              # save nm
    pushq   %r15              # save nl
    pushq   %r13              # save nj
    pushq   %r14              # save nk

    movq    %r13, %rdi        # p = nj
    movq    %r15, %rsi        # q = nl
    movq    %rbx, %rdx        # r = nm
    movq    72(%rsp), %rcx    # X = F (after pushes, F is at 72)
    movq    80(%rsp), %r8     # Y = C (after pushes, C is at 80)
    movq    88(%rsp), %r9     # Z = D (after pushes, D is at 88)
    call    product_loop

    popq    %r14
    popq    %r13
    popq    %r15
    popq    %rbx
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rdi
    popq    %rsi
    popq    %rax

    # ============================================
    # Product 3: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    pushq   %rax              # save A
    pushq   %rsi              # save B
    pushq   %rdi              # save F
    pushq   %rdx              # save C
    pushq   %rcx              # save D
    pushq   %r8               # save G
    pushq   %rbx              # save nm
    pushq   %r15              # save nl
    pushq   %r13              # save nj
    pushq   %r14              # save nk

    movq    %r12, %rdi        # p = ni
    movq    %r15, %rsi        # q = nl
    movq    %r13, %rdx        # r = nj
    movq    96(%rsp), %rcx    # X = G (after pushes, G is at 96)
    movq    %rbp, %r8         # Y = E
    movq    72(%rsp), %r9     # Z = F (after pushes, F is at 72)
    call    product_loop

    popq    %r14
    popq    %r13
    popq    %r15
    popq    %rbx
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rdi
    popq    %rsi
    popq    %rax

    # ============================================
    # Cleanup and return
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ============================================
# product_loop: computes X = Y * Z
# Arguments: rdi=p, rsi=q, rdx=r, rcx=X, r8=Y, r9=Z
# Uses: rax, rbx, r10, r11, r12, r13, r14, r15
# r12=q, r13=r, r14=X ptr, r15=Y ptr, rbx=Z ptr
product_loop:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp

    movq    %rdi, %rbp        # p
    movq    %rsi, %r12        # q
    movq    %rdx, %r13        # r
    movq    %rcx, %r14        # X
    movq    %r8, %r15         # Y
    movq    %r9, %rbx         # Z

    # Zero the X matrix
    xorl    %eax, %eax        # row index
.zero_outer:
    cmpq    %rbp, %rax
    jge     .zero_done
    movq    %r12, %r10        # q
    xorl    %r11d, %r11d      # col index
.zero_inner:
    cmpq    %r11, %r10
    jle     .zero_next_row
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r11,8)
    addq    $4, %r11
    cmpq    %r11, %r10
    jg      .zero_inner
    # scalar tail
.zero_tail:
    cmpq    %r12, %r11
    jge     .zero_next_row
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r11,8)
    incq    %r11
    cmpq    %r12, %r11
    jl      .zero_tail
.zero_next_row:
    addq    %r12, %r14        # advance X row
    incq    %rax
    jmp     .zero_outer
.zero_done:
    # Restore X
    movq    %rcx, %r14

    # Main row loop
    xorl    %eax, %eax        # i = 0
.row_loop:
    cmpq    %rbp, %rax
    jge     .row_done

    # k loop
    xorl    %r10d, %r10d      # k = 0
.k_loop:
    cmpq    %r13, %r10
    jge     .k_done

    # Broadcast Y[i][k]
    movq    %r10, %rdi
    imulq   %r13, %rax, %r11  # i * r
    addq    %rdi, %r11        # i*r + k
    vbroadcastsd (%r15,%r11,8), %ymm0

    # Z row pointer = Z + k*q
    movq    %r10, %r11
    imulq   %r12, %r11
    leaq    (%rbx,%r11,8), %r11  # Z + k*q*8

    # Vector part
    movq    %r12, %rsi
    andq    $-4, %rsi         # j_count = q & -4
    xorl    %ecx, %ecx        # j = 0
.vector_loop:
    cmpq    %rsi, %rcx
    jge     .vector_done
    vmovupd (%r14,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .vector_loop
.vector_done:

    # Scalar tail
.scalar_loop:
    cmpq    %r12, %rcx
    jge     .scalar_done
    vmovsd  (%r14,%rcx,8), %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r14,%rcx,8)
    incq    %rcx
    jmp     .scalar_loop
.scalar_done:

    incq    %r10
    jmp     .k_loop
.k_done:

    # Advance row pointers
    addq    %r12, %r14        # advance X by q
    addq    %r13, %r15        # advance Y by r
    incq    %rax
    jmp     .row_loop
.row_done:

    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size mm3, .-mm3
