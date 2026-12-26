.text
.globl mm3
.type mm3, @function

mm3:
    # System V Calling Convention:
    # rdi: long ni
    # rsi: long nj
    # rdx: long nk
    # rcx: long nl
    # r8:  long nm
    # r9:  double *E
    # 8(%rsp): const double *A (after ret addr pushed)
    # 16(%rsp): const double *B
    # 24(%rsp): double *F
    # 32(%rsp): const double *C
    # 40(%rsp): const double *D
    # 48(%rsp): double *G

    # Push callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move sizes to callee-saved registers
    movq %rdi, %r12      # r12 = ni
    movq %rsi, %r13      # r13 = nj
    movq %rdx, %r14      # r14 = nk
    movq %rcx, %r15      # r15 = nl
    movq %rax, %r8       # r8 = nm (Note: nm was passed in %r8, but we need to be careful with stack args)

    # --- Handle Stack Arguments ---
    # We need to align the stack and copy stack args to callee-saved/unused registers
    # Stack args are at 8(%rsp) ... 48(%rsp)
    
    # Global Pointers (naming conventions in assembly):
    # A (ni x nk)
    # B (nk x nj)
    # E (ni x nj)
    # C (nj x nm)
    # D (nm x nl)
    # F (nj x nl)
    # G (ni x nl)

    # Allocate locals if needed (none strictly, using regs)
    
    # Load stack args into registers
    movq 8(%rsp), %r9    # A
    movq 16(%rsp), %r10  # B
    movq 24(%rsp), %r11  # F
    movq 32(%rsp), %rbx  # C
    movq 40(%rsp), %rbp  # D
    movq 48(%rsp), %rdi  # G (Destination)

    # G is in rdi
    # E is in original r9, let's move it safely. original r9 is E.
    movq %r9, %rsi       # rsi = E
    # nm was in original r8. Let's move to rcx.
    movq %r8, %rcx       # rcx = nm

    # Register map:
    # rdi = G
    # rsi = E
    # rdx = OK? No, nk is r14.
    # rcx = nm
    # rbx = C
    # rbp = D
    # rsp = Stack
    # r8  = scratch/counter
    # r9  = A
    # r10 = B
    # r11 = F
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl


# ============================================================
# PHASE 1: E = A * B  (ni x nk * nk x nj -> ni x nj)
# ============================================================

    # We iterate i over ni (r12)
    xorq %r8, %r8       # i = 0
.loop_i_e:
    cmpq %r12, %r8
    jge .end_loop_i_e

    # Prepare row pointers
    # A row ptr: A + i * nk * 8
    movq %r8, %rax
    imulq %r14, %rax     # i * nk
    leaq (%r9, %rax, 8), %rdx  # rdx = A_row_ptr

    # E row ptr: E + i * nj * 8
    movq %r8, %rax
    imulq %r13, %rax     # i * nj
    leaq (%rsi, %rax, 8), %r15 # r15 = E_row_ptr (Temporarily borrowing nl register, need to save it later? No, nl is not needed in loop i)
    # Wait, r15 was nl. nl is not used in Phase 1. Safe to use.
    
    # Clear E row
    # Loop over j (r13)
    xorq %rax, %rax     # j = 0
.clear_e_row:
    cmpq %r13, %rax
    jge .end_clear_e_row
    movq $0, (%r15, %rax, 8)
    incq %rax
    jmp .clear_e_row
.end_clear_e_row:

    # Matrix Multiply Loop
    # k over nk (r14)
    xorq %rbp, %rbp     # k = 0 (Borrowing D pointer, not needed in Phase 1)
.outer_k_e:
    cmpq %r14, %rbp
    jge .end_outer_k_e

    # Load A[i][k]
    vmovsd (%rdx, %rbp, 8), %xmm0   # xmm0 = A_ik
    
    # Load B[k] row ptr
    # B_row_ptr = B + k * nj * 8
    movq %rbp, %rax
    imulq %r13, %rax
    leaq (%r10, %rax, 8), %rcx     # rcx = B_row_ptr (Borrowing nm register)
    
    # Vectorized update E[i][j] += A_ik * B_kj
    # Loop j over nj
    xorq %rax, %rax     # j = 0
    
    # Broadcast A_ik
    vbroadcastsd %xmm0, %ymm15

    # Process 4 doubles per iter
.e_update_loop:
    movq %r13, %rdx
    subq %rax, %rdx
    cmpq $4, %rdx
    jl .e_update_remainder

    vmovupd (%r15, %rax, 8), %ymm1        # E_block
    vmovupd (%rcx, %rax, 8), %ymm2        # B_block
    vfmadd231pd %ymm2, %ymm15, %ymm1      # E += A * B
    vmovupd %ymm1, (%r15, %rax, 8)

    addq $4, %rax
    jmp .e_update_loop

.e_update_remainder:
    cmpq $0, %rdx
    je .e_update_done
    
    # Scalar remainder
    vmovsd (%r15, %rax, 8), %xmm1
    vmovsd (%rcx, %rax, 8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd %xmm1, (%r15, %rax, 8)
    
    incq %rax
    jmp .e_update_remainder

.e_update_done:
    incq %rbp
    jmp .outer_k_e

.end_outer_k_e:
    incq %r8
    jmp .loop_i_e

.end_loop_i_e:


# ============================================================
# PHASE 2: F = C * D  (nj x nm * nm x nl -> nj x nl)
# ============================================================
# Regs restored/reset:
# ni (r12) not used
# nj (r13) - j rows
# nk (r14) not used
# nl (r15) - l cols
# nm (rcx) - k cols
    
    xorq %r8, %r8       # i = 0 (representing row of C/F, dimension nj)
.loop_i_f:
    cmpq %r13, %r8
    jge .end_loop_i_f

    # C row ptr: C + i * nm * 8
    movq %r8, %rax
    imulq %rcx, %rax
    leaq (%rbx, %rax, 8), %rdx     # rdx = C_row

    # F row ptr: F + i * nl * 8
    movq %r8, %rax
    imulq %r15, %rax
    leaq (%r11, %rax, 8), %rbp     # rbp = F_row

    # Clear F row
    xorq %rax, %rax
.clear_f_row:
    cmpq %r15, %rax
    jge .end_clear_f_row
    movq $0, (%rbp, %rax, 8)
    incq %rax
    jmp .clear_f_row
.end_clear_f_row:

    # Multiply
    xorq %r10, %r10     # k = 0 (Borrowing B ptr)
.outer_k_f:
    cmpq %rcx, %r10
    jge .end_outer_k_f

    # Load C[i][k]
    vmovsd (%rdx, %r10, 8), %xmm0

    # Load D[k] row ptr
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%rbp, %rax, 8), %r9      # r9 = D_row (Borrowing A ptr)
    # Wait, %rbp is F_row. D needs original D ptr (rbp was D, but we overwrote with F_row).
    # Ah, D was originally in %rbp.
    # Save F_row in %rbp.
    # Save D ptr in %r10? No.
    # Let's use %rdi as D_ptr_temp?
    # Original D is at stack 40(%rsp).
    movq 40(%rsp), %rdi            # rdi = D (original)
    
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%rdi, %rax, 8), %r9      # r9 = D_row

    # Update F
    vbroadcastsd %xmm0, %ymm15
    
    xorq %rax, %rax     # l = 0
.f_update_loop:
    movq %r15, %rdx
    subq %rax, %rdx
    cmpq $4, %rdx
    jl .f_update_remainder

    vmovupd (%rbp, %rax, 8), %ymm1  # F
    vmovupd (%r9, %rax, 8), %ymm2   # D
    vfmadd231pd %ymm2, %ymm15, %ymm1
    vmovupd %ymm1, (%rbp, %rax, 8)

    addq $4, %rax
    jmp .f_update_loop

.f_update_remainder:
    cmpq $0, %rdx
    je .f_update_done
    
    vmovsd (%rbp, %rax, 8), %xmm1
    vmovsd (%r9, %rax, 8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd %xmm1, (%rbp, %rax, 8)
    
    incq %rax
    jmp .f_update_remainder

.f_update_done:
    incq %r10
    jmp .outer_k_f

.end_outer_k_f:
    incq %r8
    jmp .loop_i_f

.end_loop_i_f:


# ============================================================
# PHASE 3: G = E * F  (ni x nj * nj x nl -> ni x nl)
# ============================================================
# Regs:
# ni (r12)
# nj (r13) - inner dimension
# nl (r15) - outer dimension
# E (rsi) - Must be valid. rsi was E in Phase 1, did we overwrite it?
# Phase 1: rdx, r15 (temp), rbp (temp), rcx (temp), rax. rsi (E) was safe.
# Phase 2: rdx, rbp (temp), rdi (temp), r9 (temp), r10 (temp).
# rsi (E) is safe.

    xorq %r8, %r8       # i = 0
.loop_i_g:
    cmpq %r12, %r8
    jge .end_loop_i_g

    # E row ptr
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rsi, %rax, 8), %rbx     # rbx = E_row

    # G row ptr
    movq %r8, %rax
    imulq %r15, %rax
    leaq (%rdi, %rax, 8), %rbp     # rbp = G_row
    # Wait, rdi was needed for G? Yes.
    # rdi was loaded with D in phase 2, but G was in rdi?
    # Let's check stack args.
    # 48(%rsp) was G.
    # Reload G pointer just to be safe.
    movq 48(%rsp), %rdi            # rdi = G
    leaq (%rdi, %rax, 8), %rbp     # rbp = G_row

    # Clear G row
    xorq %rax, %rax
.clear_g_row:
    cmpq %r15, %rax
    jge .end_clear_g_row
    movq $0, (%rbp, %rax, 8)
    incq %rax
    jmp .clear_g_row
.end_clear_g_row:

    # Multiply
    xorq %r10, %r10     # k = 0
.outer_k_g:
    cmpq %r13, %r10
    jge .end_outer_k_g

    # Load E[i][k]
    vmovsd (%rbx, %r10, 8), %xmm0

    # Load F[k] row ptr
    # F was at 24(%rsp)
    movq 24(%rsp), %r9
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r9, %rax, 8), %rcx      # rcx = F_row

    # Update G
    vbroadcastsd %xmm0, %ymm15
    
    xorq %rax, %rax
.g_update_loop:
    movq %r15, %rdx
    subq %rax, %rdx
    cmpq $4, %rdx
    jl .g_update_remainder

    vmovupd (%rbp, %rax, 8), %ymm1
    vmovupd (%rcx, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm15, %ymm1
    vmovupd %ymm1, (%rbp, %rax, 8)

    addq $4, %rax
    jmp .g_update_loop

.g_update_remainder:
    cmpq $0, %rdx
    je .g_update_done
    
    vmovsd (%rbp, %rax, 8), %xmm1
    vmovsd (%rcx, %rax, 8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd %xmm1, (%rbp, %rax, 8)
    
    incq %rax
    jmp .g_update_remainder

.g_update_done:
    incq %r10
    jmp .outer_k_g

.end_outer_k_g:
    incq %r8
    jmp .loop_i_g

.end_loop_i_g:

    vzeroupper

    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx

    ret
