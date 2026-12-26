    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B);
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jl      .L_epilogue
    cmpq    $3, %rsi
    jl      .L_epilogue

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n

    movq    %rsi, %r12
    salq    $3, %r12            # r12 = n * 8       (j/k stride bytes)
    movq    %rsi, %r13
    imulq   %rsi, %r13
    salq    $3, %r13            # r13 = n * n * 8   (i stride bytes)

    movq    %rsi, %r11
    subq    $2, %r11            # r11 = n - 2 (count along each axis)

    # vector count / remainder along k
    movq    %r11, %r9
    sarq    $2, %r9             # r9 = (n-2)/4
    movq    %r11, %r10
    andq    $3, %r10            # r10 = (n-2)%4

    # Constants: 0.125 and 6.0 broadcast into high ymm regs
    movabsq $0x3FC0000000000000, %rax
    movq    %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14   # ymm14 = 0.125 (needs 1 elem: use xmm reg then bcast)
    # NOTE: vbroadcastsd reads the low double of its source xmm; storing into
    # a ymm destination. Above line is fine, but let's redo cleanly via memory.
    # The prior line already got the constant into xmm14 low; vbroadcastsd
    # broadcasts xmm14's low double to ymm14. Good.

    movabsq $0x4018000000000000, %rax
    movq    %rax, %xmm13
    vbroadcastsd %xmm13, %ymm13   # ymm13 = 6.0

    movq    %rcx, %r8           # r8  = B_base (dst for pass 1)
    movq    %rdx, %rdi          # rdi = A_base (use as scratch pass ctr)

    # We need src/dst base to stay intact across the two passes per tstep.
    movq    %rdx, %rbx          # rbx = A_base
    movq    %rcx, %rbp          # rbp = B_base

.L_tstep_loop:
    # Pass 1: A -> B
    movq    %rbx, %rax
    movq    %rbp, %rsi
    call    .L_pass

    # Pass 2: B -> A
    movq    %rbp, %rax
    movq    %rbx, %rsi
    call    .L_pass

    decq    %r15
    jnz     .L_tstep_loop

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ---------------------------------------------------------------------------
# .L_pass: one full 3-D interior traversal:  dst = f(src)
#   rax = src_base
#   rsi = dst_base
#   Registers held on entry (preserved here):
#     r11 = n-2, r12 = n*8, r13 = n*n*8, r9 = (n-2)/4, r10 = (n-2)%4
#     ymm13 = 6.0 broadcast, ymm14 = 0.125 broadcast
#   Uses callee-saved rbp (src base) and rbx (dst base) -- we push them at
#   the top and restore before returning.  Also saves/restores r14/r15 (not
#   touched). r8, r12.. etc used as scratch per loop.
# ---------------------------------------------------------------------------

.L_pass:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    movq    %rax, %rbp          # rbp = src_base
    movq    %rsi, %rbx          # rbx = dst_base

    # Clobber r12/r13 temporarily to shadow the offsets; the outer caller
    # keeps its own copies in r12/r13 which we must preserve — push'd above.

    movq    $1, %edx            # i = 1

.L_i_loop:
    movq    $1, %ecx            # j = 1

.L_j_loop:
    # Compute src row pointer: src_base + i*(n*n*8) + j*(n*8) + 8
    movq    %rdx, %rsi
    imulq   %r13, %rsi
    addq    %rbp, %rsi
    movq    %rcx, %r8
    imulq   %r12, %r8
    addq    %r8, %rsi
    addq    $8, %rsi            # src at (i,j,1)

    # dst row pointer: same offsets
    movq    %rdx, %r8
    imulq   %r13, %r8
    addq    %rbx, %r8
    movq    %rcx, %rdi
    imulq   %r12, %rdi
    addq    %rdi, %r8
    addq    $8, %r8             # dst at (i,j,1)

    # ---- vector loop over k blocks of 4 ----
    movq    %r9, %rdi
    testq   %rdi, %rdi
    jz      .L_scalar_entry

.L_vec_loop:
    vmovupd (%rsi), %ymm0          # center
    vmovupd -8(%rsi), %ymm1        # k-1
    vmovupd 8(%rsi), %ymm2        # k+1

    movq    %r12, %rdi
    negq    %rdi
    vmovupd (%rsi, %rdi, 1), %ymm3   # j-1
    vmovupd (%rsi, %r12, 1), %ymm4   # j+1

    movq    %r13, %rdi
    negq    %rdi
    vmovupd (%rsi, %rdi, 1), %ymm5   # i-1
    vmovupd (%rsi, %r13, 1), %ymm6   # i+1

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm9      # ymm9 = sum of 6 neighbours

    vmulpd  %ymm0, %ymm13, %ymm10    # 6*center
    vsubpd  %ymm10, %ymm9, %ymm9     # sum - 6*center = 6-term Laplacian
    vmulpd  %ymm14, %ymm9, %ymm9    # * 0.125
    vaddpd  %ymm0, %ymm9, %ymm9      # + center

    vmovupd %ymm9, (%r8)

    addq    $32, %rsi
    addq    $32, %r8
    decq    %rdi
    jnz     .L_vec_loop

.L_scalar_entry:
    movq    %r10, %rdi
    testq   %rdi, %rdi
    jz      .L_row_done

.L_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  -8(%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2

    movq    %r12, %rdi
    negq    %rdi
    vmovsd  (%rsi, %rdi, 1), %xmm3
    vmovsd  (%rsi, %r12, 1), %xmm4

    movq    %r13, %rdi
    negq    %rdi
    vmovsd  (%rsi, %rdi, 1), %xmm5
    vmovsd  (%rsi, %r13, 1), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm9

    vmulsd  %xmm13, %xmm0, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm0, %xmm9, %xmm9

    vmovsd  %xmm9, (%r8)

    addq    $8, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .L_scalar_loop

.L_row_done:
    addq    $1, %rcx
    cmpq    %r11, %rcx
    jle     .L_j_loop

    addq    $1, %rdx
    cmpq    %r11, %rdx
    jle     .L_i_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
