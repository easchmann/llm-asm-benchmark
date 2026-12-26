.globl gemm
.text
gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rb12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $128, %rsp

    # Save arguments to stack
    movq    %rdi, -40(%rbp)       # ni
    movq    %rsi, -48(%rbp)       # nj
    movq    %rdx, -56(%rbp)       # nk
    movsd   %xmm0, -64(%rbp)      # alpha
    movsd   %xmm1, -72(%rbp)      # beta
    movq    %rcx, -80(%rbp)       # C
    movq    %r8, -88(%rbp)        # A
    movq    %r9, -96(%rbp)        # B

    # Outer loop: i = 0 .. ni-1
    xorl    %r13d, %r13d          # i = 0

.L_i_loop:
    movq    -40(%rbp), %rdi       # ni
    cmpq    %rdi, %r13
    jge     .L_done

    # Arow = A + i * nk * 8
    movq    -56(%rbp), %rdx       # nk
    movq    %rdx, %rax
    imulq   %r13, %rax
    movq    -88(%rbp), %r8        # A
    leaq    (%r8,%rax,8), %rax    # Arow
    movq    %rax, -104(%rbp)      # save Arow

    # Middle loop: j = 0 .. nj-1
    xorl    %r12d, %r12d          # j = 0

.L_j_loop:
    movq    -48(%rbp), %rsi       # nj
    cmpq    %rsi, %r12
    jge     .L_i_next

    # Accumulators (4 ymm = 4 partial sums of 4 doubles = 16 partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # ap = Arow
    movq    -104(%rbp), %r14
    # bp = B + j * 8
    movq    -96(%rbp), %r9        # B
    leaq    (%r9,%r12,8), %rbx   # bp

    # r15 = nj (B row stride in doubles)
    movq    %rsi, %r15

    # rax = nk, r10 = nk % 8, rax >>= 3
    movq    %rdx, %rax            # rdx already = nk
    movq    %rax, %r10
    andq    $7, %r10
    shrq    $3, %rax

    testq   %rax, %rax
    jz      .L_ktail_clean

.L_kclean:
    # Load 8 A values as broadcasts
    vbroadcastsd (%r14), %ymm28
    vbroadcastsd 8(%r14), %ymm27
    vbroadcastsd 16(%r14), %ymm26
    vbroadcastsd 24(%r14), %ymm25
    vbroadcastsd 32(%r14), %ymm24
    vbroadcastsd 40(%r14), %ymm23
    vbroadcastsd 48(%r14), %ymm22
    vbroadcastsd 56(%r14), %ymm21

    # Load 8 B values as broadcasts (stride = r15 * 8 bytes)
    # rbx + 0*stride, +1*stride, ...
    leaq    (%rbx,%r15,8), %rax        # stride = r15*8
    vbroadcastsd (%rbx), %ymm20
    vbroadcastsd (%rbx,%r15,8), %ymm19
    # For k=2..7 we need r15*16..r15*56 as displacement
    # Use rax as stride in bytes
    # Actually r15*8 is the stride in bytes; we can do (rbx,k) for k=1,2,3,...
    vbroadcastsd (%rax,%r15,8), %ymm18   # rbx + r15*16 = rbx + 2*stride
    vbroadcastsd (%rax,%r15,16), %ymm17  # rbx + r15*24 = rbx + 3*stride
    vbroadcastsd (%rax,%r15,24), %ymm16  # rbx + r15*32 = rbx + 4*stride
    vbroadcastsd (%rax,%r15,32), %ymm15  # rbx + r15*40 = rbx + 5*stride
    vbroadcastsd (%rax,%r15,40), %ymm14  # rbx + r15*48 = rbx + 6*stride
    vbroadcastsd (%rax,%r15,48), %ymm13  # rbx + r15*56 = rbx + 7*stride

    vfmadd231pd %ymm20, %ymm28, %ymm0
    vfmadd231pd %ymm19, %ymm27, %ymm1
    vfmadd231pd %ymm18, %ymm26, %ymm2
    vfmadd231pd %ymm17, %ymm25, %ymm3
    vfmadd231pd %ymm16, %ymm24, %ymm0
    vfmadd231pd %ymm15, %ymm23, %ymm1
    vfmadd231pd %ymm14, %ymm22, %ymm2
    vfmadd231pd %ymm13, %ymm21, %ymm3

    addq    $64, %r14
    leaq    (%rbx,%r15,64), %rbx

    decq    %rax
    jnz     .L_kclean

.L_ktail_clean:
    testq   %r10, %r10
    jz      .L_khsum_clean

.L_ktail_loop_clean:
    vbroadcastsd (%r14), %ymm28
    vbroadcastsd (%rbx), %ymm20
    vfmadd231pd %ymm20, %ymm28, %ymm0
    addq    $8, %r14
    leaq    (%rbx,%r15,8), %rbx
    decq    %r10
    jnz     .L_ktail_loop_clean

.L_khsum_clean:
    # Horizontal sum of ymm0..ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # C[i][j] = alpha * acc + beta * C[i][j]
    movsd   -64(%rbp), %xmm2        # alpha
    mulsd   %xmm2, %xmm0
    movsd   -72(%rbp), %xmm3        # beta
    movq    -80(%rbp), %rcx         # C
    movsd   (%rcx), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0
    movsd   %xmm0, (%rcx)

    incq    %r12
    addq    $8, %rcx
    movq    %rcx, -80(%rbp)         # advance C pointer
    jmp     .L_j_loop

.L_i_next:
    incq    %r13
    jmp     .L_i_loop

.L_done:
    vzeroupper
    addq    $128, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.section .note.GNU-stack, "", @progbits
