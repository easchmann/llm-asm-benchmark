.text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers and shuffle arguments */
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    8(%rsp), %rdi       # B
    movq    16(%rsp), %rsi      # C
    movq    24(%rsp), %rdx      # D
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp

    /* Constants and strides */
    movq    %r14, %rbx
    shlq    $3, %rbx            # RBX = A_stride = nk*8
    movq    %rbx, %rbp          # RBP = A_stride (saved for step 1)
    vbroadcastsd %xmm0, %ymm0   # YMM0 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm1   # YMM1 = beta  (broadcast)
    vxorpd  %ymm2, %ymm2, %ymm2 # YMM2 = 0

    /* tmp_stride = nj*8 */
    movq    %r13, %r11
    shlq    $3, %r11            # R11 = tmp_stride

    /* Step 1: tmp = alpha * A * B */
    movq    %r8, %rax           # tmp_row_ptr = tmp
    movq    %r9, %r10           # A_row_ptr   = A
    xorq    %rcx, %rcx          # i = 0

.i_loop:
    cmpq    %r12, %rcx
    jge     .i_loop_end

    /* Zero tmp[i, 0..nj-1] */
    movq    %r13, %rbx
    andq    $-4, %rbx
    shlq    $3, %rbx
    addq    %rax, %rbx          # RBX = vector_end (tmp_row_ptr + (nj&~3)*8)
    leaq    (%rax,%r11), %r15   # R15 = row_end (tmp_row_ptr + nj*8)
    movq    %rax, %rdx          # run_tmp = tmp_row_ptr
.zero_vec:
    cmpq    %rbx, %rdx
    jge     .zero_scalar
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    jmp     .zero_vec
.zero_scalar:
    cmpq    %r15, %rdx
    jge     .zero_done
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    jmp     .zero_scalar
.zero_done:

    /* k-loop */
    movq    %rdi, %rsi          # running B pointer = B base
    xorq    %r15, %r15          # k = 0
.k_loop:
    cmpq    %r14, %r15
    jge     .k_loop_end

    vmovsd  (%r10,%r15,8), %xmm3        # a = A[i*nk + k]
    vmulsd  %xmm0, %xmm3, %xmm3         # a_scaled = a * alpha
    vbroadcastsd %xmm3, %ymm3           # broadcast a_scaled to YMM3

    movq    %rax, %rdx          # run_tmp = tmp_row_ptr
.vec_loop:
    cmpq    %rbx, %rdx          # RBX holds vector_end (preserved across k)
    jge     .scalar_loop
    vmovupd (%rdx), %ymm4       # tmp_vec
    vmovupd (%rsi), %ymm5       # B_vec
    vmulpd  %ymm3, %ymm5, %ymm5 # a_scaled * B_vec
    vaddpd  %ymm4, %ymm5, %ymm4 # tmp_vec + a_scaled*B_vec
    vmovupd %ymm4, (%rdx)       # store
    addq    $32, %rdx
    addq    $32, %rsi
    jmp     .vec_loop

.scalar_loop:
    leaq    (%rax,%r11), %r9    # R9 = row_end (do not overwrite RBX)
.scalar_loop_body:
    cmpq    %r9, %rdx
    jge     .scalar_done
    vmovsd  (%rdx), %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rdx
    addq    $8, %rsi
    jmp     .scalar_loop_body
.scalar_done:

    incq    %r15
    jmp     .k_loop
.k_loop_end:

    addq    %rbp, %r10          # A_row_ptr += A_stride
    addq    %r11, %rax          # tmp_row_ptr += tmp_stride
    incq    %rcx
    jmp     .i_loop
.i_loop_end:

    /* Step 2: D = beta*D + tmp*C */
    /* Reload nl, C, D from stack */
    movq    24(%rsp), %r15      # nl (saved R15)
    movq    %r15, %rbx
    shlq    $3, %rbx            # RBX = C_stride = D_stride = nl*8
    movq    64(%rsp), %r14      # C_row_ptr = C base
    movq    72(%rsp), %rax      # D_row_ptr = D base
    movq    %r11, %rbp          # RBP = tmp_row_stride
    movq    %r8, %r10           # tmp_row_ptr = tmp base

    /* Phase 2a: Scale D by beta */
    xorq    %rcx, %rcx          # i = 0
.scale_d_loop:
    cmpq    %r12, %rcx
    jge     .scale_d_done

    movq    %r15, %rdi
    andq    $-4, %rdi
    shlq    $3, %rdi
    addq    %rax, %rdi          # RDI = D_vector_end
    movq    %rax, %r9           # run_D = D_row_ptr
.scale_vec:
    cmpq    %rdi, %r9
    jge     .scale_scalar
    vmovupd (%r9), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    addq    $32, %r9
    jmp     .scale_vec
.scale_scalar:
    leaq    (%rax,%rbx), %rdx   # RDX = row_end
.scale_scalar_body:
    cmpq    %rdx, %r9
    jge     .scale_scalar_done
    vmovsd  (%r9), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    addq    $8, %r9
    jmp     .scale_scalar_body
.scale_scalar_done:

    addq    %rbx, %rax          # next D row
    incq    %rcx
    jmp     .scale_d_loop
.scale_d_done:

    /* Phase 2b: Accumulate tmp * C into D */
    movq    72(%rsp), %rax      # reset D_row_ptr = D base
    xorq    %rcx, %rcx          # i = 0
.accum_i_loop:
    cmpq    %r12, %rcx
    jge     .accum_i_done

    movq    %r15, %rdi
    andq    $-4, %rdi
    shlq    $3, %rdi
    addq    %rax, %rdi          # RDI = D_vector_end
    xorq    %r11, %r11          # j = 0
.accum_j_loop:
    cmpq    %r13, %r11
    jge     .accum_j_done

    vmovsd  (%r10,%r11,8), %xmm5        # t = tmp[i*nj + j]
    vbroadcastsd %xmm5, %ymm5           # broadcast t
    movq    %rax, %r9           # run_D = D_row_ptr
    movq    %r14, %rsi          # run_C = C_row_ptr
.accum_vec_loop:
    cmpq    %rdi, %r9
    jge     .accum_scalar_loop
    vmovupd (%r9), %ymm3        # D_vec
    vmovupd (%rsi), %ymm4       # C_vec
    vmulpd  %ymm5, %ymm4, %ymm4 # t * C_vec
    vaddpd  %ymm3, %ymm4, %ymm3 # D_vec + t*C_vec
    vmovupd %ymm3, (%r9)
    addq    $32, %r9
    addq    $32, %rsi
    jmp     .accum_vec_loop
.accum_scalar_loop:
    leaq    (%rax,%rbx), %rdx   # RDX = row_end
.accum_scalar_body:
    cmpq    %rdx, %r9
    jge     .accum_scalar_done
    vmovsd  (%r9), %xmm3
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r9)
    addq    $8, %r9
    addq    $8, %rsi
    jmp     .accum_scalar_body
.accum_scalar_done:

    incq    %r11
    addq    %rbx, %r14          # C_row_ptr += C_stride
    jmp     .accum_j_loop
.accum_j_done:

    addq    %rbx, %rax          # D_row_ptr += D_stride
    addq    %rbp, %r10          # tmp_row_ptr += tmp_row_stride
    incq    %rcx
    jmp     .accum_i_loop
.accum_i_done:

    /* Epilogue: restore callee-saved registers and return */
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
.size mm2, .-mm2
