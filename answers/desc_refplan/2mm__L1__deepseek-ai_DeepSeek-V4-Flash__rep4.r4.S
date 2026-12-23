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

        # Save dimensions
        movq    %rdi, %r13              # ni
        movq    %rsi, %rbp              # nj
        movq    %rdx, %r12              # nk
        movq    %rcx, %rbx              # nl

        # Save pointers
        movq    %r8, %r14               # tmp (original)
        movq    %r9, %r15               # A (original)

        # Load B, C, D
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %r9           # D

        # Save alpha, beta
        vmovaps %xmm0, %xmm8
        vmovaps %xmm1, %xmm9

        # ---------------------------------------------------------------
        # Phase 1: tmp = alpha * A * B
        xorl    %edi, %edi              # i = 0
.Lp1_i:
        cmpq    %r13, %rdi
        jge     .Lp1_done

        # tmp_row = tmp + i*nj
        movq    %r14, %r8
        imulq   %rbp, %rdi              # rdi = i*nj  (careful, we need i later)
        # Save i somewhere else: use rdx? rdx is free here.
        # Actually just compute pointer without modifying i:
        movq    %rdi, %rax
        imulq   %rbp, %rax              # rax = i*nj
        leaq    (%r14,%rax,8), %r8      # r8 = tmp_row

        # A_row = A + i*nk
        movq    %rdi, %rax
        imulq   %r12, %rax              # rax = i*nk
        leaq    (%r15,%rax,8), %rsi     # rsi = A_row

        # zero tmp row
        xorl    %ecx, %ecx
.Lp1_zero:
        cmpq    %rbp, %rcx
        jge     .Lp1_zero_done
        vxorps  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero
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

        # B[k] row pointer = B + k*nj
        movq    %rdx, %rax
        imulq   %rbp, %rax              # rax = k*nj
        leaq    (%r10,%rax,8), %rcx     # rcx = B_row

        # vector part
        movq    %rbp, %rax
        andq    $-4, %rax
        xorl    %r11d, %r11d            # j = 0 (using r11 as temp)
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
        xorl    %edi, %edi              # i = 0
.Lp2_i:
        cmpq    %r13, %rdi
        jge     .Lp2_done

        # tmp_row = tmp + i*nj
        movq    %rdi, %rax
        imulq   %rbp, %rax
        leaq    (%r14,%rax,8), %r8      # r8 = tmp_row

        # D_row = D + i*nl
        movq    %rdi, %rax
        imulq   %rbx, %rax
        leaq    (%r9,%rax,8), %rsi      # rsi = D_row

        # scale D row by beta
        xorl    %ecx, %ecx
.Lp2_scale:
        cmpq    %rbx, %rcx
        jge     .Lp2_scale_done
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rcx,8)
        incq    %rcx
        jmp     .Lp2_scale
.Lp2_scale_done:

        # loop over j
        xorl    %edx, %edx              # j = 0
.Lp2_j:
        cmpq    %rbp, %rdx
        jge     .Lp2_next_i

        # broadcast tmp[i][j]
        vmovsd  (%r8,%rdx,8), %xmm0
        vbroadcastsd %xmm0, %ymm2

        # C[j] row pointer = C + j*nl
        movq    %rdx, %rax
        imulq   %rbx, %rax
        leaq    (%r11,%rax,8), %rcx     # rcx = C_row

        # vector part
        movq    %rbx, %rax
        andq    $-4, %rax
        xorl    %r15d, %r15d            # l = 0 (safe to use r15)
.Lp2_inner_v:
        cmpq    %rax, %r15
        jge     .Lp2_inner_tail
        vmovupd (%rsi,%r15,8), %ymm4
        vmovupd (%rcx,%r15,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi,%r15,8)
        addq    $4, %r15
        jmp     .Lp2_inner_v
.Lp2_inner_tail:
        cmpq    %rbx, %r15
        jge     .Lp2_inner_done
        vmovsd  (%rsi,%r15,8), %xmm0
        vmovsd  (%rcx,%r15,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r15,8)
        incq    %r15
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
