.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers and allocate stack space for loop counter
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp            # 16 bytes for i counter (keep 16-byte alignment not required but safe)

    # Register arguments: RDI=ni, RSI=nj, RDX=nk, RCX=nl
    # XMM0=alpha, XMM1=beta
    # Stack arguments (after 6 pushes + 16 bytes): 
    #   72(%rsp)=tmp, 80(%rsp)=A, 88(%rsp)=B, 96(%rsp)=C, 104(%rsp)=D
    movq    %rdi, %rbx           # ni
    movq    %rsi, %rbp           # nj
    movq    %rdx, %r12           # nk
    movq    %rcx, %r13           # nl
    movq    72(%rsp), %r14       # tmp
    movq    80(%rsp), %r15       # A
    movq    88(%rsp), %r8        # B
    movq    96(%rsp), %r9        # C
    movq    104(%rsp), %r10      # D

    # Broadcast alpha and beta to YMM0, YMM1
    vbroadcastsd  %xmm0, %ymm0   # alpha
    vbroadcastsd  %xmm1, %ymm1   # beta

    # Compute nj8, nk8, nl8 (overwrite C and D in r9, r10; they are saved on stack)
    movq    %rbp, %r11
    shlq    $3, %r11             # r11 = nj * 8
    movq    %r12, %r9
    shlq    $3, %r9              # r9 = nk * 8
    movq    %r13, %r10
    shlq    $3, %r10             # r10 = nl * 8

    # ============================================================
    # First kernel: tmp = alpha * A * B
    # ============================================================
    # Initialize i counter on stack
    movq    %rbx, -8(%rsp)       # i = ni
    # Initialize row pointers
    movq    %r15, %rdi           # ptr_A_row = A
    movq    %r14, %rsi           # ptr_tmp_row = tmp

.Lloop_i1:
    movq    -8(%rsp), %rdx
    testq   %rdx, %rdx
    jz      .Lend_loop_i1
    decq    %rdx
    movq    %rdx, -8(%rsp)

    # Vectorized loop over j (blocks of 4)
    xorq    %rax, %rax           # j_block_offset = 0
.Lloop_j_block1:
    cmpq    %r11, %rax
    jge     .Lend_j_block_main1

    vxorpd  %ymm2, %ymm2, %ymm2  # accumulator = 0

    movq    %r12, %rcx           # k = nk
    movq    %r8, %r10            # ptr_B_row = B
    movq    %rdi, %rdx           # ptr_A_elem = ptr_A_row

.Lloop_k1:
    vmovsd  (%rdx), %xmm4        # load A scalar
    vbroadcastsd %xmm4, %ymm4    # broadcast to YMM4
    vmovupd (%r10,%rax), %ymm3   # load B vector (4 doubles)
    vmulpd  %ymm4, %ymm3, %ymm3  # ymm3 = a * b
    vaddpd  %ymm3, %ymm2, %ymm2  # acc += a * b
    addq    $8, %rdx
    addq    %r11, %r10           # ptr_B_row += nj8
    decq    %rcx
    jnz     .Lloop_k1

    vmulpd  %ymm0, %ymm2, %ymm2  # acc *= alpha
    vmovupd %ymm2, (%rsi,%rax)   # store to tmp

    addq    $32, %rax            # j_block_offset += 32
    jmp     .Lloop_j_block1

.Lend_j_block_main1:
    # Remainder loop for j (scalar)
    pushq   %r9                  # save nk8
    movq    %rbp, %rcx
    andq    $-4, %rcx            # rcx = first remainder index
    movq    %rcx, %rdx           # j = start
.Lremainder_loop_j1:
    cmpq    %rbp, %rdx
    jge     .Lremainder_done1
    vxorpd  %xmm2, %xmm2, %xmm2  # accumulator = 0
    movq    %r12, %rcx           # k = nk
    movq    %rdi, %r9            # ptr_A_elem = ptr_A_row
    movq    %r8, %r10            # ptr_B_row = B
.Lremainder_loop_k1:
    vmovsd  (%r9), %xmm3
    vmovsd  (%r10,%rdx,8), %xmm4 # B[k*nj + j]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r9
    addq    %r11, %r10
    decq    %rcx
    jnz     .Lremainder_loop_k1
    vmulsd  %xmm0, %xmm2, %xmm2  # * alpha
    vmovsd  %xmm2, (%rsi,%rdx,8) # store tmp
    incq    %rdx
    jmp     .Lremainder_loop_j1

.Lremainder_done1:
    popq    %r9                  # restore nk8

    # Advance row pointers for next i
    addq    %r9, %rdi            # ptr_A_row += nk8
    addq    %r11, %rsi           # ptr_tmp_row += nj8
    jmp     .Lloop_i1

.Lend_loop_i1:

    # ============================================================
    # Second kernel: D = beta * D + tmp * C
    # ============================================================
    # Reload C and D from stack (offsets unchanged)
    movq    %r13, %r15           # save nl in r15 (r13 will be reused)
    movq    96(%rsp), %r9        # C
    movq    104(%rsp), %r8       # D

    # Reinitialize i counter
    movq    %rbx, -8(%rsp)       # i = ni
    movq    %r14, %rdi           # ptr_tmp_row = tmp
    movq    %r8, %rsi            # ptr_D_row = D

.Lloop_i2:
    movq    -8(%rsp), %rdx
    testq   %rdx, %rdx
    jz      .Lend_loop_i2
    decq    %rdx
    movq    %rdx, -8(%rsp)

    # Vectorized loop over l (blocks of 4)
    xorq    %rax, %rax           # l_block_offset = 0
.Lloop_l_block2:
    cmpq    %r10, %rax
    jge     .Lend_l_block_main2

    vxorpd  %ymm2, %ymm2, %ymm2  # accumulator = 0

    movq    %rbp, %rcx           # k = nj
    movq    %r9, %r13            # ptr_C_row = C
    movq    %rdi, %r12           # ptr_tmp_elem = ptr_tmp_row

.Lloop_k2:
    vmovsd  (%r12), %xmm4        # load tmp scalar
    vbroadcastsd %xmm4, %ymm4    # broadcast
    vmovupd (%r13,%rax), %ymm3   # load C vector
    vmulpd  %ymm4, %ymm3, %ymm3  # ymm3 = t * c
    vaddpd  %ymm3, %ymm2, %ymm2  # acc += t * c
    addq    $8, %r12
    addq    %r10, %r13           # ptr_C_row += nl8
    decq    %rcx
    jnz     .Lloop_k2

    # D = beta * D + acc
    vmovupd (%rsi,%rax), %ymm3   # load D
    vmulpd  %ymm1, %ymm3, %ymm3  # beta * D
    vaddpd  %ymm2, %ymm3, %ymm3  # + acc
    vmovupd %ymm3, (%rsi,%rax)   # store D

    addq    $32, %rax
    jmp     .Lloop_l_block2

.Lend_l_block_main2:
    # Remainder loop for l (scalar)
    movq    %r15, %rcx
    andq    $-4, %rcx            # rcx = first remainder index
    movq    %rcx, %rdx           # l = start
.Lremainder_loop_l2:
    cmpq    %r15, %rdx
    jge     .Lremainder_done2
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    %rbp, %rcx           # k = nj
    movq    %rdi, %r12           # ptr_tmp_elem = ptr_tmp_row
    movq    %r9, %r13            # ptr_C_row = C
.Lremainder_loop_k2:
    vmovsd  (%r12), %xmm3
    vmovsd  (%r13,%rdx,8), %xmm4 # C[k*nl + l]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r12
    addq    %r10, %r13
    decq    %rcx
    jnz     .Lremainder_loop_k2
    vmovsd  (%rsi,%rdx,8), %xmm3 # load D
    vmulsd  %xmm1, %xmm3, %xmm3  # beta * D
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rdx,8) # store D
    incq    %rdx
    jmp     .Lremainder_loop_l2

.Lremainder_done2:
    # Advance row pointers for next i
    addq    %r11, %rdi           # ptr_tmp_row += nj8
    addq    %r10, %rsi           # ptr_D_row += nl8
    jmp     .Lloop_i2

.Lend_loop_i2:

    # Epilogue: restore stack and registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
