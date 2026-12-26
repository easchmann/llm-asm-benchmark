.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue
    push    %rbp
    mov     %rsp, %rbp
    sub     $48, %rsp                 # reserve space for 6 register arguments

    # Save register arguments (first 6) into the reserved area
    mov     %rdi, -48(%rbp)           # ni
    mov     %rsi, -40(%rbp)           # nj
    mov     %rdx, -32(%rbp)           # nk
    mov     %rcx, -24(%rbp)           # nl
    mov     %r8,  -16(%rbp)           # nm
    mov     %r9,  -8(%rbp)            # E

    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ==================================================================
    # Kernel 1: E = A * B
    # M = ni, N = nj, K = nk
    # X = A, Y = B, Z = E
    # ==================================================================
    mov     -48(%rbp), %rdi           # ni -> M
    mov     -40(%rbp), %rsi           # nj -> N
    mov     -32(%rbp), %rdx           # nk -> K
    mov     16(%rbp), %r10            # A  -> X_base
    mov     24(%rbp), %r11            # B  -> Y_base
    mov     -8(%rbp), %r9             # E  -> Z_base
    call    kernel                    # use call/ret for flow control

    # ==================================================================
    # Kernel 2: F = C * D
    # M = nj, N = nl, K = nm
    # X = C, Y = D, Z = F
    # ==================================================================
    mov     -40(%rbp), %rdi           # nj -> M
    mov     -24(%rbp), %rsi           # nl -> N
    mov     -16(%rbp), %rdx           # nm -> K
    mov     40(%rbp), %r10            # C  -> X_base
    mov     48(%rbp), %r11            # D  -> Y_base
    mov     32(%rbp), %r9             # F  -> Z_base
    call    kernel

    # ==================================================================
    # Kernel 3: G = E * F
    # M = ni, N = nl, K = nj
    # X = E, Y = F, Z = G
    # ==================================================================
    mov     -48(%rbp), %rdi           # ni -> M
    mov     -24(%rbp), %rsi           # nl -> N
    mov     -40(%rbp), %rdx           # nj -> K
    mov     -8(%rbp),  %r10           # E  -> X_base
    mov     32(%rbp), %r11            # F  -> Y_base
    mov     56(%rbp), %r9             # G  -> Z_base
    call    kernel

    # Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $48, %rsp
    pop     %rbp
    vzeroupper
    ret

# ----------------------------------------------------------------------
# Matrix-multiply kernel: Z = X * Y
# Input registers (caller-saved, kernel clobbers all GPRs except RBP):
#   RDI = M (rows of X and Z)
#   RSI = N (columns of Y and Z)
#   RDX = K (common dimension)
#   R10 = X_base (left matrix, M x K)
#   R11 = Y_base (right matrix, K x N)
#   R9  = Z_base (result matrix, M x N)
# All GPRs and YMM0-2 are clobbered.
# ----------------------------------------------------------------------
kernel:
    # Compute strides
    mov     %rdx, %r12                # R12 = K
    shl     $3, %r12                  # stride_X = K * 8
    mov     %rsi, %r13                # R13 = N
    shl     $3, %r13                  # stride_Y = N * 8 (also stride_Z)
    mov     %r10, %r15                # X_row = X_base
    mov     %r9,  %r14                # Z_row = Z_base
    xor     %rax, %rax                # i = 0

i_loop:
    cmp     %rdi, %rax                # compare i with M
    jge     i_loop_end

    mov     %r11, %r10                # Y_row = Y_base (reset for this i)
    xor     %rbx, %rbx                # k = 0

k_loop:
    cmp     %rdx, %rbx                # compare k with K
    jge     k_loop_end

    # Broadcast X[i,k] into YMM0
    vmovsd  (%r15,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Pointers for inner loop over j
    mov     %r10, %r8                 # Y_ptr = Y_row
    mov     %r14, %r9                 # Z_ptr = Z_row

    # Vector loop (4 doubles per iteration)
    mov     %rsi, %rcx                # N
    shr     $2, %rcx                  # N_vec = N / 4
    test    %rcx, %rcx
    jz      vector_end

vector_loop:
    vmovupd (%r8), %ymm1              # load Y[k, j:j+3]
    vmovupd (%r9), %ymm2              # load Z[i, j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # YMM1 = X[i,k] * Y
    vaddpd  %ymm1, %ymm2, %ymm2       # Z += ...
    vmovupd %ymm2, (%r9)              # store
    add     $32, %r8                  # advance Y_ptr by 4*8
    add     $32, %r9                  # advance Z_ptr by 4*8
    dec     %rcx
    jnz     vector_loop

vector_end:
    # Remainder loop (N % 4 elements)
    lea     (%r10,%rsi,8), %rcx       # end_ptr = Y_row + N*8

rem_loop:
    cmp     %rcx, %r8
    jge     rem_end
    vmovsd  (%r8), %xmm1              # load scalar Y
    vmovsd  (%r9), %xmm2              # load scalar Z
    vmulsd  %xmm0, %xmm1, %xmm1       # XMM1 = X[i,k] * Y
    vaddsd  %xmm1, %xmm2, %xmm2       # Z += ...
    vmovsd  %xmm2, (%r9)              # store
    add     $8, %r8
    add     $8, %r9
    jmp     rem_loop

rem_end:
    inc     %rbx                      # k++
    add     %r13, %r10                # Y_row += stride_Y
    jmp     k_loop

k_loop_end:
    add     %r12, %r15                # X_row += stride_X
    add     %r13, %r14                # Z_row += stride_Z
    inc     %rax                      # i++
    jmp     i_loop

i_loop_end:
    ret

.size mm3, .-mm3
