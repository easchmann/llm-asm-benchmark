        .text
        .globl mm3
        .type mm3, @function

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        # Save all original pointer arguments on stack
        # Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
        # Stack args at entry: 8(rsp)=A, 16(rsp)=B, 24(rsp)=F, 32(rsp)=C, 40(rsp)=D, 48(rsp)=G
        # After 6 pushes (48 bytes) and sub 64, offset = 112

        movq    %r9, 0(%rsp)            # save E
        movq    120(%rsp), %rax
        movq    %rax, 8(%rsp)           # A
        movq    128(%rsp), %rax
        movq    %rax, 16(%rsp)          # B
        movq    136(%rsp), %rax
        movq    %rax, 24(%rsp)          # F
        movq    144(%rsp), %rax
        movq    %rax, 32(%rsp)          # C
        movq    152(%rsp), %rax
        movq    %rax, 40(%rsp)          # D
        movq    160(%rsp), %rax
        movq    %rax, 48(%rsp)          # G

        # Preserve size registers in callee-saved or on stack
        movq    %rdi, 56(%rsp)          # ni
        movq    %rsi, 64(%rsp)          # nj
        movq    %rdx, 72(%rsp)          # nk
        movq    %rcx, 80(%rsp)          # nl
        movq    %r8, 88(%rsp)           # nm

        # =============================================
        # Product 1: E = A * B
        #   p = ni, r = nk, q = nj
        # =============================================
        movq    56(%rsp), %rdi          # ni
        movq    64(%rsp), %rsi          # nj
        movq    72(%rsp), %rdx          # nk

        movq    %rsi, %r10
        andq    $-4, %r10               # r10 = nj & ~3

        xorl    %eax, %eax              # i = 0
.Lp1_i:
        cmpq    %rdi, %rax
        jge     .Lp1_done

        # E row pointer
        movq    %rax, %r11
        imulq   %rsi, %r11
        movq    0(%rsp), %r9            # E
        leaq    (%r9,%r11,8), %r11

        # Zero row
        xorl    %ecx, %ecx
.Lp1_zero_vec:
        cmpq    %r10, %rcx
        jae     .Lp1_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
        cmpq    %rsi, %rcx
        jge     .Lp1_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero_scalar
.Lp1_zero_done:

        # k loop
        xorl    %r8d, %r8d              # k = 0
.Lp1_k:
        cmpq    %rdx, %r8
        jge     .Lp1_next

        # broadcast A[i][k]
        movq    %rax, %r12
        imulq   %rdx, %r12
        addq    %r8, %r12
        movq    8(%rsp), %r13           # A
        vbroadcastsd (%r13,%r12,8), %ymm0

        # B[k][j] row pointer
        movq    %r8, %r12
        imulq   %rsi, %r12
        movq    16(%rsp), %r13          # B
        leaq    (%r13,%r12,8), %r14

        # j loop
        xorl    %ecx, %ecx
.Lp1_j_vec:
        cmpq    %r10, %rcx
        jae     .Lp1_j_scalar
        vmovupd (%r14,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%rcx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_j_vec
.Lp1_j_scalar:
        cmpq    %rsi, %rcx
        jge     .Lp1_j_done
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%rcx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rcx,8)
        incq    %rcx
        jmp     .Lp1_j_scalar
.Lp1_j_done:

        incq    %r8
        jmp     .Lp1_k

.Lp1_next:
        incq    %rax
        jmp     .Lp1_i
.Lp1_done:

        # =============================================
        # Product 2: F = C * D
        #   p = nj, r = nm, q = nl
        # =============================================
        movq    64(%rsp), %rsi          # nj
        movq    88(%rsp), %r8           # nm
        movq    80(%rsp), %rcx          # nl

        movq    %rcx, %r10
        andq    $-4, %r10               # r10 = nl & ~3

        xorl    %eax, %eax              # i = 0
.Lp2_i:
        cmpq    %rsi, %rax
        jge     .Lp2_done

        # F row pointer
        movq    %rax, %r11
        imulq   %rcx, %r11
        movq    24(%rsp), %r9           # F
        leaq    (%r9,%r11,8), %r11

        # Zero row
        xorl    %edx, %edx
.Lp2_zero_vec:
        cmpq    %r10, %rdx
        jae     .Lp2_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_zero_vec
.Lp2_zero_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp2_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp2_zero_scalar
.Lp2_zero_done:

        # k loop
        xorl    %ebx, %ebx              # k = 0
.Lp2_k:
        cmpq    %r8, %rbx
        jge     .Lp2_next

        # broadcast C[i][k]
        movq    %rax, %r12
        imulq   %r8, %r12
        addq    %rbx, %r12
        movq    32(%rsp), %r13          # C
        vbroadcastsd (%r13,%r12,8), %ymm0

        # D[k][j] row pointer
        movq    %rbx, %r12
        imulq   %rcx, %r12
        movq    40(%rsp), %r13          # D
        leaq    (%r13,%r12,8), %r14

        # j loop
        xorl    %edx, %edx
.Lp2_j_vec:
        cmpq    %r10, %rdx
        jae     .Lp2_j_scalar
        vmovupd (%r14,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%rdx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_j_vec
.Lp2_j_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp2_j_done
        vmovsd  (%r14,%rdx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%rdx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp2_j_scalar
.Lp2_j_done:

        incq    %rbx
        jmp     .Lp2_k

.Lp2_next:
        incq    %rax
        jmp     .Lp2_i
.Lp2_done:

        # =============================================
        # Product 3: G = E * F
        #   p = ni, r = nj, q = nl
        # =============================================
        movq    56(%rsp), %rdi          # ni
        movq    64(%rsp), %rsi          # nj
        movq    80(%rsp), %rcx          # nl

        movq    %rcx, %r10
        andq    $-4, %r10               # r10 = nl & ~3

        xorl    %eax, %eax              # i = 0
.Lp3_i:
        cmpq    %rdi, %rax
        jge     .Lp3_done

        # G row pointer
        movq    %rax, %r11
        imulq   %rcx, %r11
        movq    48(%rsp), %r9           # G
        leaq    (%r9,%r11,8), %r11

        # Zero row
        xorl    %edx, %edx
.Lp3_zero_vec:
        cmpq    %r10, %rdx
        jae     .Lp3_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp3_zero_vec
.Lp3_zero_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp3_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp3_zero_scalar
.Lp3_zero_done:

        # k loop
        xorl    %ebx, %ebx              # k = 0
.Lp3_k:
        cmpq    %rsi, %rbx
        jge     .Lp3_next

        # broadcast E[i][k]
        movq    %rax, %r12
        imulq   %rsi, %r12
        addq    %rbx, %r12
        movq    0(%rsp), %r13           # E
        vbroadcastsd (%r13,%r12,8), %ymm0

        # F[k][j] row pointer
        movq    %rbx, %r12
        imulq   %rcx, %r12
        movq    24(%rsp), %r13          # F
        leaq    (%r13,%r12,8), %r14

        # j loop
        xorl    %edx, %edx
.Lp3_j_vec:
        cmpq    %r10, %rdx
        jae     .Lp3_j_scalar
        vmovupd (%r14,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%rdx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp3_j_vec
.Lp3_j_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp3_j_done
        vmovsd  (%r14,%rdx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%rdx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp3_j_scalar
.Lp3_j_done:

        incq    %rbx
        jmp     .Lp3_k

.Lp3_next:
        incq    %rax
        jmp     .Lp3_i
.Lp3_done:

        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size mm3, .-mm3
