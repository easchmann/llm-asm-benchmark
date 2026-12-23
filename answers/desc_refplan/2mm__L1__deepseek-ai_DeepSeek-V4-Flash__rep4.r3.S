        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save arguments in callee-saved registers for the whole routine
        movq    %rdi, %r13              # ni
        movq    %rsi, %rbp              # nj
        movq    %rdx, %r12              # nk
        movq    %rcx, %rbx              # nl
        movq    %r8, %r14               # tmp
        movq    %r9, %r15               # A

        # Stack args after 6 pushes: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %r9           # D

        # Keep alpha in xmm8, beta in xmm9
        vmovaps %xmm0, %xmm8
        vmovaps %xmm1, %xmm9

        # ---------------------------------------------------------------
        # Phase 1: tmp = alpha * A * B
        # r13 = ni, rbp = nj, r12 = nk, r14 = tmp, r15 = A, r10 = B
        xorl    %edi, %edi              # i = 0
.Lp1_i:
        cmpq    %r13, %rdi
        jge     .Lp1_done

        # row pointers
        leaq    (%r14,%rdi,8), %r8      # r8 = &tmp[i][0]   (i * 8 because tmp is double*, each element 8 bytes)
        leaq    (%r15,%rdi,8), %rsi     # rsi = &A[i][0]

        # zero tmp row: length nj in rbp
        movq    %rbp, %rax
        andq    $-4, %rax               # vector count
        xorl    %ecx, %ecx
.Lp1_zero_v:
        cmpq    %rax, %rcx
        jge     .Lp1_zero_tail
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%r8,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_zero_v
.Lp1_zero_tail:
        cmpq    %rbp, %rcx
        jge     .Lp1_zero_done
        vxorps  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero_tail
.Lp1_zero_done:

        # loop over k
        xorl    %edx, %edx              # k = 0
.Lp1_k:
        cmpq    %r12, %rdx
        jge     .Lp1_next_i

        # s = alpha * A[i][k]
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm2

        # B[k] row pointer
        leaq    (%r10,%rdx,8), %rcx     # rcx = &B[k][0]

        # vector part
        movq    %rbp, %rax
        andq    $-4, %rax
        xorl    %r11d, %r11d            # j = 0
.Lp1_inner_v:
        cmpq    %rax, %r11
        jge     .Lp1_inner_tail
        vmovupd (%r8,%r11,8), %ymm4
        vmovupd (%rcx,%r11,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%r11,8)
        addq    $4, %r11
        jmp     .Lp1_inner_v
.Lp1_inner_tail:
        cmpq    %rbp, %r11
        jge     .Lp1_inner_done
        vmovsd  (%r8,%r11,8), %xmm0
        vmovsd  (%rcx,%r11,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r11,8)
        incq    %r11
        jmp     .Lp1_inner_tail
.Lp1_inner_done:
        incq    %rdx
        jmp     .Lp1_k

.Lp1_next_i:
        incq    %rdi
        jmp     .Lp1_i
.Lp1_done:

        # ---------------------------------------------------------------
        # Phase 2: D = beta * D + tmp * C
        # r13 = ni, rbx = nl, rbp = nj, r14 = tmp, r11 = C, r9 = D
        xorl    %edi, %edi              # i = 0
.Lp2_i:
        cmpq    %r13, %rdi
        jge     .Lp2_done

        leaq    (%r9,%rdi,8), %r8       # r8 = &D[i][0]
        leaq    (%r14,%rdi,8), %rsi     # rsi = &tmp[i][0]

        # scale D row by beta : length nl in rbx
        movq    %rbx, %rax
        andq    $-4, %rax
        xorl    %ecx, %ecx
.Lp2_scale_v:
        cmpq    %rax, %rcx
        jge     .Lp2_scale_tail
        vmovupd (%r8,%rcx,8), %ymm4
        vmulpd  %ymm9, %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp2_scale_v
.Lp2_scale_tail:
        cmpq    %rbx, %rcx
        jge     .Lp2_scale_done
        vmovsd  (%r8,%rcx,8), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Lp2_scale_tail
.Lp2_scale_done:

        # loop over j
        xorl    %edx, %edx              # j = 0
.Lp2_j:
        cmpq    %rbp, %rdx
        jge     .Lp2_next_i

        # broadcast tmp[i][j]
        vmovsd  (%rsi,%rdx,8), %xmm0
        vbroadcastsd %xmm0, %ymm2

        # C[j] row pointer
        leaq    (%r11,%rdx,8), %rcx     # rcx = &C[j][0]

        # vector part over l
        movq    %rbx, %rax
        andq    $-4, %rax
        xorl    %edi, %edi              # l = 0
.Lp2_inner_v:
        cmpq    %rax, %rdi
        jge     .Lp2_inner_tail
        vmovupd (%r8,%rdi,8), %ymm4
        vmovupd (%rcx,%rdi,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rdi,8)
        addq    $4, %rdi
        jmp     .Lp2_inner_v
.Lp2_inner_tail:
        cmpq    %rbx, %rdi
        jge     .Lp2_inner_done
        vmovsd  (%r8,%rdi,8), %xmm0
        vmovsd  (%rcx,%rdi,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rdi,8)
        incq    %rdi
        jmp     .Lp2_inner_tail
.Lp2_inner_done:
        incq    %rdx
        jmp     .Lp2_j

.Lp2_next_i:
        incq    %rdi
        jmp     .Lp2_i
.Lp2_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
