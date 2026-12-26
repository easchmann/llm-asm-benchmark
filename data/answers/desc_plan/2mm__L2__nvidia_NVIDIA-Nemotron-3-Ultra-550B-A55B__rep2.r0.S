.section .text
.globl mm2
.type mm2, @function

mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up stack frame
    # ------------------------------------------------------------
    # Load stack-resident arguments (B, C, D) before pushing
    mov     8(%rsp), %r10          # B (7th integer arg)
    mov     16(%rsp), %r11         # C (8th integer arg)
    mov     24(%rsp), %rax         # D (9th integer arg)

    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Allocate 88 bytes of local storage (16-byte aligned after this)
    sub     $88, %rsp

    # Move register arguments into callee-saved registers for persistent use
    mov     %rdi, %rbx             # ni
    mov     %rsi, %rbp             # nj
    mov     %rdx, %r12             # nk
    mov     %rcx, %r13             # nl
    mov     %r8,  %r14             # tmp
    mov     %r9,  %r15             # A

    # Save B, C, D pointers into local stack frame
    mov     %r10, 40(%rsp)         # B_ptr
    mov     %r11, 48(%rsp)         # C_ptr
    mov     %rax, 56(%rsp)         # D_ptr

    # Save alpha and beta (from xmm0, xmm1) as doubles on stack
    vmovsd  %xmm0, 64(%rsp)        # alpha
    vmovsd  %xmm1, 72(%rsp)        # beta

    # Precompute row strides in bytes (columns * 8)
    mov     %r12, %rax             # nk
    sal     $3, %rax
    mov     %rax, 0(%rsp)          # stride_A = nk*8

    mov     %rbp, %rax             # nj
    sal     $3, %rax
    mov     %rax, 8(%rsp)          # stride_B = nj*8
    mov     %rax, 16(%rsp)         # stride_tmp = nj*8

    mov     %r13, %rax             # nl
    sal     $3, %rax
    mov     %rax, 24(%rsp)         # stride_C = nl*8
    mov     %rax, 32(%rsp)         # stride_D = nl*8

    # ------------------------------------------------------------
    # Phase 0: Zero tmp (ni x nj)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0
    xor     %rax, %rax             # i = 0
.L_zero_i:
    cmp     %rbx, %rax
    jge     .L_zero_done

    # tmp_row = tmp + i * stride_tmp
    mov     %r14, %rcx             # tmp base
    mov     16(%rsp), %rdx         # stride_tmp
    imul    %rax, %rdx
    add     %rdx, %rcx             # tmp_row in RCX

    xor     %rsi, %rsi             # j = 0
.L_zero_vec:
    cmp     %rbp, %rsi
    jge     .L_zero_scalar
    lea     4(%rsi), %rdi
    cmp     %rbp, %rdi
    jg      .L_zero_scalar

    vmovupd %ymm0, (%rcx, %rsi, 8) # store 4 zeros
    add     $4, %rsi
    jmp     .L_zero_vec

.L_zero_scalar:
    cmp     %rbp, %rsi
    jge     .L_zero_next_i
    vmovsd  %xmm0, (%rcx, %rsi, 8)
    inc     %rsi
    jmp     .L_zero_scalar

.L_zero_next_i:
    inc     %rax
    jmp     .L_zero_i

.L_zero_done:

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # ------------------------------------------------------------
    vbroadcastsd 64(%rsp), %ymm0   # YMM0 = alpha (broadcast)

    xor     %rax, %rax             # i = 0
.L_phase1_i:
    cmp     %rbx, %rax
    jge     .L_phase1_done

    # Precompute i * stride_A and i * stride_tmp
    mov     0(%rsp), %rdx          # stride_A
    imul    %rax, %rdx
    mov     %rdx, %r8              # i_stride_A

    mov     16(%rsp), %rdx         # stride_tmp
    imul    %rax, %rdx
    mov     %rdx, %r9              # i_stride_tmp

    xor     %rcx, %rcx             # k = 0
.L_phase1_k:
    cmp     %r12, %rcx
    jge     .L_phase1_next_i

    # Load A[i][k], compute a = alpha * A[i][k], broadcast to YMM1
    lea     (%r15, %r8), %rdx      # A_row = A + i*stride_A
    vmovsd  (%rdx, %rcx, 8), %xmm1 # A[i][k]
    vmulsd  64(%rsp), %xmm1, %xmm1 # alpha * A[i][k]
    vbroadcastsd %xmm1, %ymm1

    # B_row = B + k * stride_B
    mov     40(%rsp), %rdx         # B_ptr
    mov     8(%rsp), %rsi          # stride_B
    imul    %rcx, %rsi
    add     %rsi, %rdx             # B_row in RDX

    # tmp_row = tmp + i * stride_tmp (in R9)
    lea     (%r14, %r9), %rsi      # tmp_row in RSI

    xor     %rdi, %rdi             # j = 0
.L_phase1_vec:
    cmp     %rbp, %rdi
    jge     .L_phase1_scalar
    lea     4(%rdi), %r10
    cmp     %rbp, %r10
    jg      .L_phase1_scalar

    vmovupd (%rdx, %rdi, 8), %ymm2 # load B[k][j:j+4]
    vmovupd (%rsi, %rdi, 8), %ymm3 # load tmp[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3# tmp += a * B
    vmovupd %ymm3, (%rsi, %rdi, 8)

    add     $4, %rdi
    jmp     .L_phase1_vec

.L_phase1_scalar:
    cmp     %rbp, %rdi
    jge     .L_phase1_next_k
    vmovsd  (%rdx, %rdi, 8), %xmm2
    vmovsd  (%rsi, %rdi, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi, %rdi, 8)
    inc     %rdi
    jmp     .L_phase1_scalar

.L_phase1_next_k:
    inc     %rcx
    jmp     .L_phase1_k

.L_phase1_next_i:
    inc     %rax
    jmp     .L_phase1_i

.L_phase1_done:

    # ------------------------------------------------------------
    # Phase 2: D = beta * D
    # ------------------------------------------------------------
    vbroadcastsd 72(%rsp), %ymm0   # YMM0 = beta

    xor     %rax, %rax             # i = 0
.L_phase2_i:
    cmp     %rbx, %rax
    jge     .L_phase2_done

    # D_row = D + i * stride_D
    mov     56(%rsp), %rcx         # D_ptr
    mov     32(%rsp), %rdx         # stride_D
    imul    %rax, %rdx
    add     %rdx, %rcx             # D_row in RCX

    xor     %rsi, %rsi             # l = 0
.L_phase2_vec:
    cmp     %r13, %rsi
    jge     .L_phase2_scalar
    lea     4(%rsi), %rdi
    cmp     %r13, %rdi
    jg      .L_phase2_scalar

    vmovupd (%rcx, %rsi, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx, %rsi, 8)

    add     $4, %rsi
    jmp     .L_phase2_vec

.L_phase2_scalar:
    cmp     %r13, %rsi
    jge     .L_phase2_next_i
    vmovsd  (%rcx, %rsi, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx, %rsi, 8)
    inc     %rsi
    jmp     .L_phase2_scalar

.L_phase2_next_i:
    inc     %rax
    jmp     .L_phase2_i

.L_phase2_done:

    # ------------------------------------------------------------
    # Phase 3: D += tmp * C
    # ------------------------------------------------------------
    xor     %rax, %rax             # i = 0
.L_phase3_i:
    cmp     %rbx, %rax
    jge     .L_phase3_done

    # Precompute i * stride_D
    mov     32(%rsp), %rdx         # stride_D
    imul    %rax, %rdx
    mov     %rdx, %r8              # i_stride_D

    xor     %rcx, %rcx             # j = 0
.L_phase3_j:
    cmp     %rbp, %rcx
    jge     .L_phase3_next_i

    # Load tmp[i][j], broadcast to YMM1
    mov     16(%rsp), %rdx         # stride_tmp
    imul    %rax, %rdx
    lea     (%r14, %rdx), %rsi     # tmp_row
    vmovsd  (%rsi, %rcx, 8), %xmm1 # tmp[i][j]
    vbroadcastsd %xmm1, %ymm1

    # C_row = C + j * stride_C
    mov     48(%rsp), %rdx         # C_ptr
    mov     24(%rsp), %rsi         # stride_C
    imul    %rcx, %rsi
    add     %rsi, %rdx             # C_row in RDX

    # D_row = D + i * stride_D (in R8)
    mov     56(%rsp), %rsi         # D_ptr
    add     %r8, %rsi              # D_row in RSI

    xor     %rdi, %rdi             # l = 0
.L_phase3_vec:
    cmp     %r13, %rdi
    jge     .L_phase3_scalar
    lea     4(%rdi), %r10
    cmp     %r13, %r10
    jg      .L_phase3_scalar

    vmovupd (%rdx, %rdi, 8), %ymm2 # load C[j][l:l+4]
    vmovupd (%rsi, %rdi, 8), %ymm3 # load D[i][l:l+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3# D += t * C
    vmovupd %ymm3, (%rsi, %rdi, 8)

    add     $4, %rdi
    jmp     .L_phase3_vec

.L_phase3_scalar:
    cmp     %r13, %rdi
    jge     .L_phase3_next_j
    vmovsd  (%rdx, %rdi, 8), %xmm2
    vmovsd  (%rsi, %rdi, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi, %rdi, 8)
    inc     %rdi
    jmp     .L_phase3_scalar

.L_phase3_next_j:
    inc     %rcx
    jmp     .L_phase3_j

.L_phase3_next_i:
    inc     %rax
    jmp     .L_phase3_i

.L_phase3_done:

    # ------------------------------------------------------------
    # Epilogue: restore registers and return
    # ------------------------------------------------------------
    add     $88, %rsp              # deallocate locals
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm2, .-mm2
