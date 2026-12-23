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

        # Stack layout after pushes (48 bytes pushed):
        # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G

        # Save pointer arguments in callee-saved registers for entire routine:
        movq    56(%rsp), %r12    # A
        movq    64(%rsp), %r13    # B
        movq    72(%rsp), %r14    # F (output)
        movq    80(%rsp), %rbp    # C
        movq    88(%rsp), %rbx    # D
        movq    96(%rsp), %r15    # G

        # ------------------------------------------------------------
        # Product 1: E = A * B
        #   p=ni, r=nk, q=nj
        #   E in r9, A in r12, B in r13
        # ------------------------------------------------------------
        movq    %rsi, %r10
        andq    $-4, %r10          # r10 = nj & ~3 (vector count)

        movq    %r9, %r11          # r11 = E pointer for row traversal
        xorl    %eax, %eax         # i = 0
.Lp1_i:
        cmpq    %rdi, %rax
        jge     .Lp1_done

        # Zero row i of E (length nj)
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
        xorl    %edx, %edx         # k = 0
.Lp1_k:
        cmpq    %rdx, %rsi         # compare with nk (we need nk in a register)
        # Actually nk is in rdx. We'll use a separate register for k.
        # Fix: use r8 as k? No, r8=nm needed later.
        # Use rbp? rbp=C. Use r15? r15=G.
        # Use a stack slot: we'll use rbp for k in product 1.
        # Let's restart more carefully.

        # ---------- START REPLACEMENT ----------
        # Product 1 uses rbx as k, rbp as row pointer for E
        # ---------- END REPLACEMENT -----------

        # I'll rewrite the whole function cleanly:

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

        # Stack: 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G

        # Save pointers
        movq    56(%rsp), %r12    # A
        movq    64(%rsp), %r13    # B
        movq    72(%rsp), %r14    # F
        movq    80(%rsp), %rbp    # C
        movq    88(%rsp), %rbx    # D
        movq    96(%rsp), %r15    # G

        # ------------------------------------------------------------
        # Product 1: E = A * B
        #   p=ni, r=nk, q=nj
        #   E in r9, A in r12, B in r13
        # ------------------------------------------------------------
        movq    %rsi, %r10
        andq    $-4, %r10          # r10 = nj & ~3

        xorl    %eax, %eax         # i = 0
.Lp1_i:
        cmpq    %rdi, %rax
        jge     .Lp1_done

        # Zero row of E: E + i*nj
        movq    %rax, %r11
        imulq   %rsi, %r11
        leaq    (%r9,%r11,8), %r11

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

        # k loop (k from 0 to nk-1)
        xorl    %ebp, %ebp         # k = 0
.Lp1_k:
        cmpq    %rdx, %rbp
        jge     .Lp1_next_row

        # broadcast A[i][k] = A[i*nk + k]
        movq    %rax, %r12_tmp     # save i
        movq    %rax, %r14
        imulq   %rdx, %r14         # i*nk
        addq    %rbp, %r14         # i*nk + k
        vbroadcastsd (%r12,%r14,8), %ymm0

        # B row k: B[k*nj + 0..nj-1]
        movq    %rbp, %r14
        imulq   %rsi, %r14         # k*nj
        leaq    (%r13,%r14,8), %r14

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

        incq    %rbp
        jmp     .Lp1_k

.Lp1_next_row:
        incq    %rax
        jmp     .Lp1_i
.Lp1_done:

        # ------------------------------------------------------------
        # Product 2: F = C * D
        #   p=nj, r=nm, q=nl
        #   F in r14, C in rbp, D in rbx
        # ------------------------------------------------------------
        movq    %rcx, %r10
        andq    $-4, %r10          # r10 = nl & ~3

        xorl    %eax, %eax         # i = 0
.Lp2_i:
        cmpq    %rsi, %rax
        jge     .Lp2_done

        # Zero row of F: F + i*nl
        movq    %rax, %r11
        imulq   %rcx, %r11
        leaq    (%r14,%r11,8), %r11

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

        # k loop (k from 0 to nm-1)
        xorl    %ebx, %ebx         # k = 0, but we need D base in rbx - save first
        movq    %rbx, %r13         # save D base in r13
        xorl    %ebx, %ebx         # k = 0
.Lp2_k:
        cmpq    %r8, %rbx
        jge     .Lp2_next_row

        # broadcast C[i][k] = C[i*nm + k]
        movq    %rax, %r14_tmp     # save i
        movq    %rax, %r12
        imulq   %r8, %r12          # i*nm
        addq    %rbx, %r12         # i*nm + k
        vbroadcastsd (%rbp,%r12,8), %ymm0

        # D row k: D[k*nl + 0..nl-1]
        movq    %rbx, %r12
        imulq   %rcx, %r12         # k*nl
        leaq    (%r13,%r12,8), %r12  # r12 now = D row k

        # j loop
        xorl    %edx, %edx
.Lp2_j_vec:
        cmpq    %r10, %rdx
        jae     .Lp2_j_scalar
        vmovupd (%r12,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%rdx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_j_vec
.Lp2_j_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp2_j_done
        vmovsd  (%r12,%rdx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%rdx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp2_j_scalar
.Lp2_j_done:

        incq    %rbx
        jmp     .Lp2_k

.Lp2_next_row:
        incq    %rax
        movq    %r13, %rbx         # restore D base
        jmp     .Lp2_i
.Lp2_done:

        # ------------------------------------------------------------
        # Product 3: G = E * F
        #   p=ni, r=nj, q=nl
        #   G in r15, E in r9, F in r14
        # ------------------------------------------------------------
        movq    %rcx, %r10
        andq    $-4, %r10          # r10 = nl & ~3

        xorl    %eax, %eax         # i = 0
.Lp3_i:
        cmpq    %rdi, %rax
        jge     .Lp3_done

        # Zero row of G: G + i*nl
        movq    %rax, %r11
        imulq   %rcx, %r11
        leaq    (%r15,%r11,8), %r11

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

        # k loop (k from 0 to nj-1)
        xorl    %ebx, %ebx         # k = 0
.Lp3_k:
        cmpq    %rsi, %rbx
        jge     .Lp3_next_row

        # broadcast E[i][k] = E[i*nj + k]
        movq    %rax, %r12
        imulq   %rsi, %r12         # i*nj
        addq    %rbx, %r12         # i*nj + k
        vbroadcastsd (%r9,%r12,8), %ymm0

        # F row k: F[k*nl + 0..nl-1]
        movq    %rbx, %r12
        imulq   %rcx, %r12         # k*nl
        leaq    (%r14,%r12,8), %r12  # r12 = F row k

        # j loop
        xorl    %edx, %edx
.Lp3_j_vec:
        cmpq    %r10, %rdx
        jae     .Lp3_j_scalar
        vmovupd (%r12,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%rdx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp3_j_vec
.Lp3_j_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp3_j_done
        vmovsd  (%r12,%rdx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%rdx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp3_j_scalar
.Lp3_j_done:

        incq    %rbx
        jmp     .Lp3_k

.Lp3_next_row:
        incq    %rax
        jmp     .Lp3_i
.Lp3_done:

        # restore callee-saved registers
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size mm3, .-mm3
