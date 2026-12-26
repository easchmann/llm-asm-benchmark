# mm2: tmp = alpha * A * B ;  D = beta * D + tmp * C
#
# Arguments (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B, C, D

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
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %rbx          # D
        pushq   %r8                     # save tmp base at 0(%rsp)

        vbroadcastsd %xmm1, %ymm15      # beta broadcast

        movq    %r8, %r13               # tmp row pointer
        movq    %r9, %r14               # A row pointer
        movq    %rsi, %r8
        andq    $-4, %r8                # nj rounded down to multiple of 4
        movq    %rcx, %r9
        andq    $-4, %r9                # nl rounded down to multiple of 4

# ---------------- Phase 1: tmp = alpha * A * B ----------------
        xorq    %r12, %r12              # i = 0
.L1i:
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax
.L1z:
        cmpq    %r8, %rax
        jge     .L1zt
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L1z
.L1zt:
        cmpq    %rsi, %rax
        jge     .L1zd
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .L1zt
.L1zd:
        movq    %r10, %r15              # B row pointer
        xorl    %ebp, %ebp              # k = 0
.L1k:
        vmulsd  (%r14,%rbp,8), %xmm0, %xmm3     # alpha * A[i][k]
        vbroadcastsd %xmm3, %ymm3
        xorl    %eax, %eax
.L1j:
        cmpq    %r8, %rax
        jge     .L1jt
        vmulpd  (%r15,%rax,8), %ymm3, %ymm4
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L1j
.L1jt:
        cmpq    %rsi, %rax
        jge     .L1jd
        vmulsd  (%r15,%rax,8), %xmm3, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .L1jt
.L1jd:
        leaq    (%r15,%rsi,8), %r15     # next B row
        incq    %rbp
        cmpq    %rdx, %rbp
        jl      .L1k

        leaq    (%r13,%rsi,8), %r13     # next tmp row
        leaq    (%r14,%rdx,8), %r14     # next A row
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L1i

# ---------------- Phase 2: D = beta * D + tmp * C ----------------
        movq    (%rsp), %r13            # tmp row pointer
        xorq    %r12, %r12              # i = 0
.L2i:
        xorl    %eax, %eax
.L2s:
        cmpq    %r9, %rax
        jge     .L2st
        vmulpd  (%rbx,%rax,8), %ymm15, %ymm4
        vmovupd %ymm4, (%rbx,%rax,8)
        addq    $4, %rax
        jmp     .L2s
.L2st:
        cmpq    %rcx, %rax
        jge     .L2sd
        vmulsd  (%rbx,%rax,8), %xmm1, %xmm4
        vmovsd  %xmm4, (%rbx,%rax,8)
        incq    %rax
        jmp     .L2st
.L2sd:
        movq    %r11, %r15              # C row pointer
        xorl    %ebp, %ebp              # k = 0
.L2k:
        vbroadcastsd (%r13,%rbp,8), %ymm3       # tmp[i][k]
        xorl    %eax, %eax
.L2j:
        cmpq    %r9, %rax
        jge     .L2jt
        vmulpd  (%r15,%rax,8), %ymm3, %ymm4
        vaddpd  (%rbx,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rbx,%rax,8)
        addq    $4, %rax
        jmp     .L2j
.L2jt:
        cmpq    %rcx, %rax
        jge     .L2jd
        vmulsd  (%r15,%rax,8), %xmm3, %xmm4
        vaddsd  (%rbx,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rbx,%rax,8)
        incq    %rax
        jmp     .L2jt
.L2jd:
        leaq    (%r15,%rcx,8), %r15     # next C row
        incq    %rbp
        cmpq    %rsi, %rbp
        jl      .L2k

        leaq    (%rbx,%rcx,8), %rbx     # next D row
        leaq    (%r13,%rsi,8), %r13     # next tmp row
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L2i

        addq    $8, %rsp                # drop saved tmp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
