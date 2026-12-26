.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up stack frame
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp          # allocate local storage (keeps 16-byte alignment)

    # Save size arguments into callee-saved registers
    mov     %rdi, %r12         # ni
    mov     %rsi, %r13         # nj
    mov     %rdx, %r14         # nk
    mov     %rcx, %r15         # nl
    mov     %r8,  %rbx         # nm
    # %r9 = E (output of first multiplication, input of third)
    # Save E base to stack (it's passed in %r9, not on stack)
    mov     %r9, -40(%rbp)     # E_base

    # Precompute strides in bytes (size * 8) and store on stack
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, -8(%rbp)     # nj8
    mov     %r14, %rax
    shl     $3, %rax
    mov     %rax, -16(%rbp)    # nk8
    mov     %r15, %rax
    shl     $3, %rax
    mov     %rax, -24(%rbp)    # nl8
    mov     %rbx, %rax
    shl     $3, %rax
    mov     %rax, -32(%rbp)    # nm8

    ################################################################
    # 1) E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
    ################################################################

    # Zero E (ni x nj)
    mov     -40(%rbp), %rdi    # E base
    mov     %rdi, %rsi         # rowE
    xor     %rax, %rax         # i = 0
.zero_E_i:
    cmp     %r12, %rax
    jge     .zero_E_done
    mov     %r13, %rcx
    shr     $2, %rcx           # full_chunks = nj/4
    xor     %rdx, %rdx         # chunk index
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_E_vec:
    cmp     %rcx, %rdx
    jge     .zero_E_scalar
    vmovupd %ymm0, (%rsi,%rdx,32)
    inc     %rdx
    jmp     .zero_E_vec
.zero_E_scalar:
    mov     %r13, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .zero_E_next_i
    mov     %r13, %r9
    sub     %rdx, %r9          # first remainder index
.zero_E_scalar_loop:
    cmp     %r13, %r9
    jge     .zero_E_next_i
    movq    $0, (%rsi,%r9,8)
    inc     %r9
    jmp     .zero_E_scalar_loop
.zero_E_next_i:
    add     -8(%rbp), %rsi     # rowE += nj8
    inc     %rax
    jmp     .zero_E_i
.zero_E_done:

    # Multiply: E = A * B
    mov     16(%rbp), %rdi     # A base
    mov     24(%rbp), %rsi     # B base
    mov     -40(%rbp), %r9     # E base
    mov     %rdi, %r10         # rowA = A
    mov     %r9,  %r11         # rowE = E
    xor     %rax, %rax         # i = 0
.matmul1_i:
    cmp     %r12, %rax
    jge     .matmul1_done
    xor     %rdx, %rdx         # k = 0
    mov     %rsi, %r8          # rowB = B
.matmul1_k:
    cmp     %r14, %rdx
    jge     .matmul1_k_done
    vmovsd  (%r10,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    mov     %r13, %rcx
    shr     $2, %rcx           # full_chunks
    test    %rcx, %rcx
    jz      .matmul1_scalar
    xor     %rdi, %rdi         # chunk index (reuse %rdi)
.matmul1_vec:
    cmp     %rcx, %rdi
    jge     .matmul1_scalar
    vmovupd (%r8,%rdi,32), %ymm1      # B[k][j]
    vmovupd (%r11,%rdi,32), %ymm2     # E[i][j]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdi,32)
    inc     %rdi
    jmp     .matmul1_vec
.matmul1_scalar:
    mov     %r13, %rdi
    and     $3, %rdi
    test    %rdi, %rdi
    jz      .matmul1_k_next
    mov     %r13, %r9
    sub     %rdi, %r9
.matmul1_scalar_loop:
    cmp     %r13, %r9
    jge     .matmul1_k_next
    vmovsd  (%r8,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%r9,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9,8)
    inc     %r9
    jmp     .matmul1_scalar_loop
.matmul1_k_next:
    add     -8(%rbp), %r8      # rowB += nj8
    inc     %rdx
    jmp     .matmul1_k
.matmul1_k_done:
    add     -16(%rbp), %r10    # rowA += nk8
    add     -8(%rbp), %r11     # rowE += nj8
    inc     %rax
    jmp     .matmul1_i
.matmul1_done:

    ################################################################
    # 2) F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl)
    ################################################################

    # Zero F (nj x nl)
    mov     32(%rbp), %rdi     # F base
    mov     %rdi, %rsi         # rowF
    xor     %rax, %rax         # i = 0
.zero_F_i:
    cmp     %r13, %rax
    jge     .zero_F_done
    mov     %r15, %rcx
    shr     $2, %rcx           # full_chunks = nl/4
    xor     %rdx, %rdx
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_F_vec:
    cmp     %rcx, %rdx
    jge     .zero_F_scalar
    vmovupd %ymm0, (%rsi,%rdx,32)
    inc     %rdx
    jmp     .zero_F_vec
.zero_F_scalar:
    mov     %r15, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .zero_F_next_i
    mov     %r15, %r9
    sub     %rdx, %r9
.zero_F_scalar_loop:
    cmp     %r15, %r9
    jge     .zero_F_next_i
    movq    $0, (%rsi,%r9,8)
    inc     %r9
    jmp     .zero_F_scalar_loop
.zero_F_next_i:
    add     -24(%rbp), %rsi    # rowF += nl8
    inc     %rax
    jmp     .zero_F_i
.zero_F_done:

    # Multiply: F = C * D
    mov     40(%rbp), %rdi     # C base
    mov     48(%rbp), %rsi     # D base
    mov     32(%rbp), %r9      # F base
    mov     %rdi, %r10         # rowC
    mov     %r9,  %r11         # rowF
    xor     %rax, %rax         # i = 0
.matmul2_i:
    cmp     %r13, %rax
    jge     .matmul2_done
    xor     %rdx, %rdx         # k = 0
    mov     %rsi, %r8          # rowD
.matmul2_k:
    cmp     %rbx, %rdx
    jge     .matmul2_k_done
    vmovsd  (%r10,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    mov     %r15, %rcx
    shr     $2, %rcx           # full_chunks = nl/4
    test    %rcx, %rcx
    jz      .matmul2_scalar
    xor     %rdi, %rdi
.matmul2_vec:
    cmp     %rcx, %rdi
    jge     .matmul2_scalar
    vmovupd (%r8,%rdi,32), %ymm1
    vmovupd (%r11,%rdi,32), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdi,32)
    inc     %rdi
    jmp     .matmul2_vec
.matmul2_scalar:
    mov     %r15, %rdi
    and     $3, %rdi
    test    %rdi, %rdi
    jz      .matmul2_k_next
    mov     %r15, %r9
    sub     %rdi, %r9
.matmul2_scalar_loop:
    cmp     %r15, %r9
    jge     .matmul2_k_next
    vmovsd  (%r8,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%r9,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9,8)
    inc     %r9
    jmp     .matmul2_scalar_loop
.matmul2_k_next:
    add     -24(%rbp), %r8     # rowD += nl8
    inc     %rdx
    jmp     .matmul2_k
.matmul2_k_done:
    add     -32(%rbp), %r10    # rowC += nm8
    add     -24(%rbp), %r11    # rowF += nl8
    inc     %rax
    jmp     .matmul2_i
.matmul2_done:

    ################################################################
    # 3) G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
    ################################################################

    # Zero G (ni x nl)
    mov     56(%rbp), %rdi     # G base
    mov     %rdi, %rsi         # rowG
    xor     %rax, %rax         # i = 0
.zero_G_i:
    cmp     %r12, %rax
    jge     .zero_G_done
    mov     %r15, %rcx
    shr     $2, %rcx           # full_chunks = nl/4
    xor     %rdx, %rdx
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_G_vec:
    cmp     %rcx, %rdx
    jge     .zero_G_scalar
    vmovupd %ymm0, (%rsi,%rdx,32)
    inc     %rdx
    jmp     .zero_G_vec
.zero_G_scalar:
    mov     %r15, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .zero_G_next_i
    mov     %r15, %r9
    sub     %rdx, %r9
.zero_G_scalar_loop:
    cmp     %r15, %r9
    jge     .zero_G_next_i
    movq    $0, (%rsi,%r9,8)
    inc     %r9
    jmp     .zero_G_scalar_loop
.zero_G_next_i:
    add     -24(%rbp), %rsi    # rowG += nl8
    inc     %rax
    jmp     .zero_G_i
.zero_G_done:

    # Multiply: G = E * F
    mov     -40(%rbp), %rdi    # E base
    mov     32(%rbp), %rsi     # F base
    mov     56(%rbp), %r9      # G base
    mov     %rdi, %r10         # rowE
    mov     %r9,  %r11         # rowG
    xor     %rax, %rax         # i = 0
.matmul3_i:
    cmp     %r12, %rax
    jge     .matmul3_done
    xor     %rdx, %rdx         # k = 0
    mov     %rsi, %r8          # rowF
.matmul3_k:
    cmp     %r13, %rdx
    jge     .matmul3_k_done
    vmovsd  (%r10,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    mov     %r15, %rcx
    shr     $2, %rcx           # full_chunks = nl/4
    test    %rcx, %rcx
    jz      .matmul3_scalar
    xor     %rdi, %rdi
.matmul3_vec:
    cmp     %rcx, %rdi
    jge     .matmul3_scalar
    vmovupd (%r8,%rdi,32), %ymm1
    vmovupd (%r11,%rdi,32), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdi,32)
    inc     %rdi
    jmp     .matmul3_vec
.matmul3_scalar:
    mov     %r15, %rdi
    and     $3, %rdi
    test    %rdi, %rdi
    jz      .matmul3_k_next
    mov     %r15, %r9
    sub     %rdi, %r9
.matmul3_scalar_loop:
    cmp     %r15, %r9
    jge     .matmul3_k_next
    vmovsd  (%r8,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%r9,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9,8)
    inc     %r9
    jmp     .matmul3_scalar_loop
.matmul3_k_next:
    add     -24(%rbp), %r8     # rowF += nl8
    inc     %rdx
    jmp     .matmul3_k
.matmul3_k_done:
    add     -8(%rbp), %r10     # rowE += nj8
    add     -24(%rbp), %r11    # rowG += nl8
    inc     %rax
    jmp     .matmul3_i
.matmul3_done:

    # Epilogue
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
