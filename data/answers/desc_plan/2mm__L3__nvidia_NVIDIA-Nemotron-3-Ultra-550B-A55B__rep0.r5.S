.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up stack frame
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save 7th and 8th args (tmp and A) before they are overwritten
    movq    %r8, %rbx          # tmp base
    movq    %r9, %rbp          # A base

    # Load stack arguments: B (9th), C (10th), D (11th)
    # After 6 pushes, they are at 56(%rsp), 64(%rsp), 72(%rsp)
    movq    56(%rsp), %r10     # B base
    movq    64(%rsp), %r11     # C base
    movq    72(%rsp), %r8      # D base

    # Allocate stack frame: 96 bytes (keeps 16-byte alignment for data)
    # Offsets from RSP after subq:
    #   0-7   : stride_A
    #   8-15  : stride_B
    #   16-23 : stride_tmp
    #   24-31 : stride_C
    #   32-39 : stride_D
    #   40-47 : saved D base
    #   48-63 : saved XMM8 (16 bytes, unaligned store)
    #   64-79 : saved XMM9 (16 bytes, unaligned store)
    #   80-95 : padding
    subq    $96, %rsp

    # Save callee-saved XMM registers (use unaligned move, stack may be 8 mod 16)
    vmovupd %xmm8, 48(%rsp)
    vmovupd %xmm9, 64(%rsp)

    # Save D base for phase 2
    movq    %r8, 40(%rsp)

    # Integer arguments -> callee-saved
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl

    # Scalar arguments -> XMM8/XMM9
    vmovapd %xmm0, %xmm8       # alpha
    vmovapd %xmm1, %xmm9       # beta

    # ------------------------------------------------------------
    # Pre-compute strides (bytes) and store on stack
    # ------------------------------------------------------------
    # stride_A  = nk * 8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, 0(%rsp)

    # stride_B  = nj * 8
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, 8(%rsp)

    # stride_tmp = nj * 8
    movq    %rax, 16(%rsp)

    # stride_C  = nl * 8
    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, 24(%rsp)

    # stride_D  = nl * 8
    movq    %rax, 32(%rsp)

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B   (ni x nj)
    # ------------------------------------------------------------
    # Registers:
    #   R8  = current A row pointer
    #   R9  = stride_A
    #   R10 = B base (constant)
    #   R11 = current tmp row pointer
    #   R12 = ni
    #   R13 = nj
    #   R14 = nk
    #   RSI = stride_B
    #   RDI = nj_vec (nj & ~3)
    #   RAX = i loop counter
    #   RCX = j_vec loop counter (step 4)
    #   RDX = k loop counter
    #   RBP = B_row_ptr (B + k*stride_B)
    #   YMM0 = accumulator
    #   YMM1 = broadcast A[i,k]
    #   YMM2 = B vector (4 doubles)
    #   YMM3 = broadcast alpha

    movq    %rbp, %r8          # A_row_ptr = A base
    movq    %rbx, %r11         # tmp_row_ptr = tmp base
    movq    0(%rsp), %r9       # stride_A
    movq    8(%rsp), %rsi      # stride_B

    # Compute nj_vec = nj & ~3
    movq    %r13, %rdi
    andq    $-4, %rdi          # nj_vec

    xorq    %rax, %rax         # i = 0
.L_p1_outer:
    cmpq    %r12, %rax
    jge     .L_p1_outer_done

    # Vector loop over j (4 doubles per iteration)
    xorq    %rcx, %rcx         # j_vec = 0
.L_p1_vec:
    cmpq    %rdi, %rcx
    jge     .L_p1_vec_done

    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0

    # Set up B_row_ptr = B base
    movq    %r10, %rbp
    xorq    %rdx, %rdx         # k = 0
.L_p1_k:
    cmpq    %r14, %rdx
    jge     .L_p1_k_done

    # Load A[i,k] (scalar) and broadcast
    vmovsd  (%r8,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load B[k, j_vec:j_vec+3] (4 doubles)
    vmovupd (%rbp,%rcx,8), %ymm2

    # FMA: acc += A[i,k] * B[k, j_vec:j_vec+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    %rsi, %rbp               # B_row_ptr += stride_B
    incq    %rdx
    jmp     .L_p1_k

.L_p1_k_done:
    # Multiply accumulator by alpha
    vbroadcastsd %xmm8, %ymm3        # broadcast alpha
    vmulpd  %ymm3, %ymm0, %ymm0

    # Store to tmp
    vmovupd %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx                 # j_vec += 4
    jmp     .L_p1_vec

.L_p1_vec_done:
    # Scalar remainder for j = nj_vec .. nj-1
    movq    %r13, %rdx               # nj
    subq    %rcx, %rdx               # remaining count
    jz      .L_p1_scalar_done
    # j_rem starts at rcx (which is nj_vec)
.L_p1_scalar_outer:
    # Scalar dot product for one j
    vxorpd  %xmm0, %xmm0, %xmm0      # scalar accumulator
    # B_row_ptr = B_base + j_rem*8
    leaq    (%r10,%rcx,8), %rbp
    xorq    %rdi, %rdi               # k = 0 (use RDI for k, stride_B stays in RSI)
.L_p1_scalar_k:
    cmpq    %r14, %rdi
    jge     .L_p1_scalar_k_done
    vmovsd  (%r8,%rdi,8), %xmm1      # A[i,k]
    vmulsd  (%rbp), %xmm1, %xmm1     # A[i,k] * B[k,j_rem]
    vaddsd  %xmm1, %xmm0, %xmm0      # acc += ...
    addq    %rsi, %rbp               # B_row_ptr += stride_B
    incq    %rdi
    jmp     .L_p1_scalar_k

.L_p1_scalar_k_done:
    # Multiply by alpha and store
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)

    incq    %rcx
    decq    %rdx
    jnz     .L_p1_scalar_outer

.L_p1_scalar_done:
    # Advance to next row
    addq    %r9, %r8          # A_row_ptr += stride_A
    addq    16(%rsp), %r11    # tmp_row_ptr += stride_tmp
    incq    %rax
    jmp     .L_p1_outer

.L_p1_outer_done:
    # ------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C   (ni x nl)
    # ------------------------------------------------------------
    # Registers:
    #   R8  = current D row pointer (restored from saved D base)
    #   R9  = stride_D
    #   R10 = C base (constant)
    #   R11 = current tmp row pointer
    #   R12 = ni
    #   R13 = nj
    #   R15 = nl
    #   RSI = stride_C
    #   RDI = nl_vec (nl & ~3)
    #   RAX = i loop counter
    #   RCX = l_vec loop counter (step 4)
    #   RDX = j loop counter
    #   RBP = C_row_ptr (C + j*stride_C + l_vec*8)
    #   YMM0 = accumulator (beta*D + sum)
    #   YMM1 = broadcast tmp[i,j]
    #   YMM2 = C vector (4 doubles)
    #   YMM3 = broadcast beta

    # Restore D base
    movq    40(%rsp), %r8      # D base
    movq    %rbx, %r11         # tmp_row_ptr = tmp base
    movq    32(%rsp), %r9      # stride_D
    movq    24(%rsp), %rsi     # stride_C

    # Compute nl_vec = nl & ~3
    movq    %r15, %rdi
    andq    $-4, %rdi          # nl_vec

    xorq    %rax, %rax         # i = 0
.L_p2_outer:
    cmpq    %r12, %rax
    jge     .L_p2_outer_done

    # Vector loop over l (4 doubles per iteration)
    xorq    %rcx, %rcx         # l_vec = 0
.L_p2_vec:
    cmpq    %rdi, %rcx
    jge     .L_p2_vec_done

    # Load D[i, l_vec:l_vec+3]
    vmovupd (%r8,%rcx,8), %ymm0
    # Multiply by beta
    vbroadcastsd %xmm9, %ymm3
    vmulpd  %ymm3, %ymm0, %ymm0

    # Loop over j
    xorq    %rdx, %rdx         # j = 0
    # C_row_ptr for j=0: C base + l_vec*8
    leaq    (%r10,%rcx,8), %rbp
.L_p2_j:
    cmpq    %r13, %rdx
    jge     .L_p2_j_done

    # Load tmp[i,j] (scalar) and broadcast
    vmovsd  (%r11,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load C[j, l_vec:l_vec+3]
    vmovupd (%rbp), %ymm2

    # FMA: acc += tmp[i,j] * C[j, l_vec:l_vec+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    %rsi, %rbp               # C_row_ptr += stride_C
    incq    %rdx
    jmp     .L_p2_j

.L_p2_j_done:
    # Store to D
    vmovupd %ymm0, (%r8,%rcx,8)

    addq    $4, %rcx                 # l_vec += 4
    jmp     .L_p2_vec

.L_p2_vec_done:
    # Scalar remainder for l = nl_vec .. nl-1
    movq    %r15, %rdx               # nl
    subq    %rcx, %rdx               # remaining count
    jz      .L_p2_scalar_done
    # l_rem starts at rcx (which is nl_vec)
.L_p2_scalar_outer:
    # Scalar accumulator for one l
    vmovsd  (%r8,%rcx,8), %xmm0      # D[i,l_rem]
    vmulsd  %xmm9, %xmm0, %xmm0      # beta * D[i,l_rem]

    # C_row_ptr = C base + l_rem*8
    leaq    (%r10,%rcx,8), %rbp
    xorq    %rdi, %rdi               # j = 0 (use RDI for j, stride_C stays in RSI)
.L_p2_scalar_j:
    cmpq    %r13, %rdi
    jge     .L_p2_scalar_j_done

    vmovsd  (%r11,%rdi,8), %xmm1     # tmp[i,j]
    vmulsd  (%rbp), %xmm1, %xmm1     # tmp[i,j] * C[j,l_rem]
    vaddsd  %xmm1, %xmm0, %xmm0      # acc += ...

    addq    %rsi, %rbp               # C_row_ptr += stride_C
    incq    %rdi
    jmp     .L_p2_scalar_j

.L_p2_scalar_j_done:
    vmovsd  %xmm0, (%r8,%rcx,8)

    incq    %rcx
    decq    %rdx
    jnz     .L_p2_scalar_outer

.L_p2_scalar_done:
    # Advance to next row
    addq    16(%rsp), %r11    # tmp_row_ptr += stride_tmp
    addq    %r9, %r8          # D_row_ptr += stride_D
    incq    %rax
    jmp     .L_p2_outer

.L_p2_outer_done:
    # ------------------------------------------------------------
    # Epilogue: restore stack and registers
    # ------------------------------------------------------------
    # Restore callee-saved XMM registers (unaligned)
    vmovupd 48(%rsp), %xmm8
    vmovupd 64(%rsp), %xmm9

    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
