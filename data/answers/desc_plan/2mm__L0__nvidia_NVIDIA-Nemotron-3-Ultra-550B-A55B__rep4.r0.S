.section .text
.align 32
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# Arguments:
#   RDI = ni, RSI = nj, RDX = nk, RCX = nl
#   XMM0 = alpha, XMM1 = beta
#   R8 = tmp, R9 = A
#   Stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D

mm2:
    # ---------- Prologue: load stack args and save callee-saved registers ----------
    mov     8(%rsp), %r10           # B base
    mov     16(%rsp), %r11          # C base
    mov     24(%rsp), %r9           # D base

    mov     %rdi, %r12              # ni
    mov     %rsi, %r13              # nj
    mov     %rdx, %r14              # nk
    mov     %rcx, %r15              # nl
    mov     %r8,  %rbx              # tmp base
    mov     %r9,  %rbp              # A base
    vmovsd  %xmm0, %xmm2            # alpha
    vmovsd  %xmm1, %xmm3            # beta

    push    %rbp                    # save A base (callee-saved)
    push    %rbx                    # save tmp base
    push    %r12                    # save ni
    push    %r13                    # save nj
    push    %r14                    # save nk
    push    %r15                    # save nl

    sub     $16, %rsp               # align stack to 32 bytes, spill C and D bases
    mov     %r11, 8(%rsp)           # save C base
    mov     %r9,  (%rsp)            # save D base

    # ---------- Phase 1: tmp = alpha * A * B ----------
    # R12 = ni, R13 = nj, R14 = nk, R15 = A_row (running)
    # RBX = tmp base, RBP = A base (saved), R10 = B base
    # XMM2 = alpha

    # Precompute stride_tmp = nj * 8
    mov     %r13, %r8
    shl     $3, %r8                 # R8 = stride_tmp

    # Zero tmp matrix (ni * nj elements) - we'll zero row by row in outer loop
    # But we can zero the whole thing first for simplicity
    # Actually, we zero each row at start of i loop

    # Initialize loop registers
    mov     %rbx, %rax              # tmp_row = tmp base
    mov     %rbp, %r15              # A_row = A base (R15 now holds running A row)
    mov     %r10, %r9               # B_row = B base (R9 now holds running B row)

    test    %r12, %r12              # if ni == 0 skip (but ni >= 1 per spec)
    je      .phase1_done

.phase1_i_loop:
    # Zero tmp_row[0:nj]
    vxorpd  %ymm4, %ymm4, %ymm4     # zero vector
    mov     %rax, %rdi              # tmp_ptr = tmp_row
    mov     %r13, %rcx              # count = nj
    shr     $2, %rcx                # vec_count = nj / 4
    test    %rcx, %rcx
    je      .phase1_zero_scalar
.phase1_zero_vec:
    vmovupd %ymm4, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jne     .phase1_zero_vec
.phase1_zero_scalar:
    mov     %r13, %rcx
    and     $3, %rcx                # remainder = nj % 4
    test    %rcx, %rcx
    je      .phase1_zero_done
.phase1_zero_scalar_loop:
    vmovsd  %xmm4, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jne     .phase1_zero_scalar_loop
.phase1_zero_done:

    # Inner k loop
    mov     %r14, %rcx              # k = nk
    test    %rcx, %rcx
    je      .phase1_i_next

    mov     %r9, %r10               # B_row (saved in R10, but we use R9 as running)
    # Actually R9 is B_row, R10 is B base. Let's use R9 as B_row.
    # R15 is A_row
    # R10 is B base (constant)
    # We'll keep B_row in R9

.phase1_k_loop:
    # Load a = alpha * A[A_ptr]
    vmovsd  (%r15), %xmm4           # load A[i*nk + k]
    vmulsd  %xmm2, %xmm4, %xmm4     # a = alpha * A_element
    vbroadcastsd %xmm4, %ymm4       # broadcast to vector

    # Vector loop over j
    mov     %rax, %rsi              # tmp_ptr = tmp_row
    mov     %r9, %rdi               # B_ptr = B_row
    mov     %r13, %rdx
    shr     $2, %rdx                # vec_count = nj / 4
    test    %rdx, %rdx
    je      .phase1_k_scalar
.phase1_k_vec:
    vmovupd (%rdi), %ymm0           # load 4 B elements
    vmovupd (%rsi), %ymm1           # load 4 tmp elements
    vfmadd231pd %ymm0, %ymm4, %ymm1 # tmp += a * B
    vmovupd %ymm1, (%rsi)           # store 4 tmp elements
    add     $32, %rsi
    add     $32, %rdi
    dec     %rdx
    jne     .phase1_k_vec

.phase1_k_scalar:
    mov     %r13, %rdx
    and     $3, %rdx                # remainder
    test    %rdx, %rdx
    je      .phase1_k_next
.phase1_k_scalar_loop:
    vmovsd  (%rdi), %xmm0           # load B element
    vmovsd  (%rsi), %xmm1           # load tmp element
    vfmadd231sd %xmm0, %xmm4, %xmm1 # tmp += a * B
    vmovsd  %xmm1, (%rsi)           # store tmp element
    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jne     .phase1_k_scalar_loop

.phase1_k_next:
    add     $8, %r15                # A_ptr += 8 (next element in A row)
    add     %r8, %r9                # B_row += stride_tmp (next row of B)
    dec     %rcx
    jne     .phase1_k_loop

.phase1_i_next:
    add     %r8, %rax               # tmp_row += stride_tmp
    # A_row += nk * 8
    lea     (%r15, %r14, 8), %r15   # A_row += nk*8
    mov     %r10, %r9               # B_row = B base (reset for next i)
    dec     %r12
    jne     .phase1_i_loop

.phase1_done:
    # ---------- Phase 2: D = beta * D + tmp * C ----------
    # Reload saved values from stack
    # Stack layout after prologue:
    #   0(%rsp) = D base
    #   8(%rsp) = C base
    #   16(%rsp) = saved r15 (nl)
    #   24(%rsp) = saved r14 (nk)
    #   32(%rsp) = saved r13 (nj)
    #   40(%rsp) = saved r12 (ni)
    #   48(%rsp) = saved rbx (tmp base)
    #   56(%rsp) = saved rbp (A base)
    mov     40(%rsp), %r12          # ni
    mov     16(%rsp), %r14          # nl (was saved r15)
    mov     8(%rsp), %r11           # C base
    mov     (%rsp), %r9             # D base -> D_row
    # RBX = tmp base, R13 = nj, XMM3 = beta

    # Precompute strides
    mov     %r13, %r8
    shl     $3, %r8                 # stride_tmp = nj * 8
    mov     %r14, %r15
    shl     $3, %r15                # stride_D = nl * 8

    # Initialize running pointers
    mov     %rbx, %rax              # tmp_row = tmp base
    mov     %r11, %r10              # C_ptr = C base (will advance through C)

    test    %r12, %r12
    je      .phase2_done

.phase2_i_loop:
    # Scale D_row by beta
    mov     %r9, %rdi               # D_ptr = D_row
    mov     %r14, %rcx              # count = nl
    shr     $2, %rcx                # vec_count = nl / 4
    test    %rcx, %rcx
    je      .phase2_scale_scalar
.phase2_scale_vec:
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0     # broadcast beta? beta is in xmm3
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jne     .phase2_scale_vec
.phase2_scale_scalar:
    mov     %r14, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    je      .phase2_scale_done
.phase2_scale_scalar_loop:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jne     .phase2_scale_scalar_loop
.phase2_scale_done:

    # Accumulate tmp_row * C into D_row
    mov     %rax, %rsi              # tmp_k_ptr = tmp_row
    mov     %r13, %rcx              # k = nj
    test    %rcx, %rcx
    je      .phase2_i_next

.phase2_k_loop:
    vmovsd  (%rsi), %xmm4           # load t = tmp[i*nj + k]
    vbroadcastsd %xmm4, %ymm4       # broadcast to vector
    add     $8, %rsi                # tmp_k_ptr += 8

    mov     %r9, %rdi               # D_ptr = D_row
    # C_ptr is in R10, already pointing to C[k*nl]

    mov     %r14, %rdx              # count = nl
    shr     $2, %rdx                # vec_count
    test    %rdx, %rdx
    je      .phase2_k_scalar
.phase2_k_vec:
    vmovupd (%r10), %ymm0           # load 4 C elements
    vmovupd (%rdi), %ymm1           # load 4 D elements
    vfmadd231pd %ymm0, %ymm4, %ymm1 # D += t * C
    vmovupd %ymm1, (%rdi)           # store 4 D elements
    add     $32, %rdi
    add     $32, %r10
    dec     %rdx
    jne     .phase2_k_vec

.phase2_k_scalar:
    mov     %r14, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    je      .phase2_k_next
.phase2_k_scalar_loop:
    vmovsd  (%r10), %xmm0           # load C element
    vmovsd  (%rdi), %xmm1           # load D element
    vfmadd231sd %xmm0, %xmm4, %xmm1 # D += t * C
    vmovsd  %xmm1, (%rdi)           # store D element
    add     $8, %rdi
    add     $8, %r10
    dec     %rdx
    jne     .phase2_k_scalar_loop

.phase2_k_next:
    dec     %rcx
    jne     .phase2_k_loop

.phase2_i_next:
    add     %r8, %rax               # tmp_row += stride_tmp
    add     %r15, %r9               # D_row += stride_D
    mov     %r11, %r10              # C_ptr = C base (reset for next i)
    dec     %r12
    jne     .phase2_i_loop

.phase2_done:
    # ---------- Epilogue ----------
    add     $16, %rsp               # deallocate spill space
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
