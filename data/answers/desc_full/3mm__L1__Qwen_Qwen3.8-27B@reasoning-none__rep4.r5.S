# x86-64 Linux, System V ABI
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Arguments (System V):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E (double *)
#   [rsp+8]  = A
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G

.text
.globl mm3
.type mm3, @function

mm3:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx

    mov rbp, rsp
    sub rsp, 48

    # Save sizes
    mov [rbp-8],  rdi      # ni
    mov [rbp-16], rsi      # nj
    mov [rbp-24], rdx      # nk
    mov [rbp-32], rcx      # nl
    mov [rbp-40], r8       # nm
    mov [rbp-48], r9       # E

    # Save pointers from stack
    mov [rbp-56], r10      # A (will load from [rsp+8] but rsp has changed, so load before sub)
    # Actually we need to load from original stack. Let's reload.
    # The stack at entry: [rsp+0]=return addr, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    # After push rbp (rsp-8), push r15 (rsp-16), push r14 (rsp-24), push r13 (rsp-32), push r12 (rsp-40), push rbx (rsp-48), sub rsp, 48 (rsp-96 total from original entry)
    # So original [rsp+8] is now [rsp+96+8] = [rsp+104]?
    # Let's just use the stack frame relative to new rsp.
    # Original rsp = rbp + 48 + 6*8 = rbp + 96
    # A = [original_rsp + 8] = [rbp + 96 + 8] = [rbp + 104]
    # B = [original_rsp + 16] = [rbp + 112]
    # F = [original_rsp + 24] = [rbp + 120]
    # C = [original_rsp + 32] = [rbp + 128]
    # D = [original_rsp + 40] = [rbp + 136]
    # G = [original_rsp + 48] = [rbp + 144]

    # Let's re-calculate offsets properly.
    # Entry: rbp = rsp
    # Push 6 regs: rsp -= 48
    # Sub 48: rsp -= 48
    # So original rsp is at [rbp - 96]? No.
    # mov rbp, rsp; sub rsp, 48
    # Before mov rbp, rsp: rsp pointed to return addr.
    # After 6 pushes: rsp is 48 bytes lower than return addr.
    # mov rbp, rsp: rbp = address of return addr - 48.
    # sub rsp, 48: rsp = rbp - 48.
    # So original [rsp+8] (A) is at [rbp + 48 + 8] = [rbp + 56]
    # Let's verify:
    # Stack grows down.
    # Return addr is at [old_rsp].
    # A is at [old_rsp + 8].
    # We push 6 regs, so new_rsp = old_rsp - 48.
    # mov rbp, new_rsp => rbp = old_rsp - 48.
    # So old_rsp = rbp + 48.
    # A is at [old_rsp + 8] = [rbp + 48 + 8] = [rbp + 56].
    # B is at [rbp + 64].
    # F is at [rbp + 72].
    # C is at [rbp + 80].
    # D is at [rbp + 88].
    # G is at [rbp + 96].

    mov r12, [rbp+56]      # A
    mov r13, [rbp+64]      # B
    mov r14, [rbp-48]      # E
    mov r15, [rbp-24]      # nk
    mov rbx, [rbp-16]      # nj
    mov rax, [rbp-8]       # ni

    # ============ E = A * B ============
    # A: ni x nk, B: nk x nj, E: ni x nj
    # For i in 0..ni-1:
    #   For j in 0..nj-1:
    #     sum = 0
    #     For k in 0..nk-1:
    #       sum += A[i][k] * B[k][j]
    #     E[i][j] = sum

    test rax, rax
    jle .e_done

    # Outer loop: i from 0 to ni-1
    xor rcx, rcx           # rcx = i
.e_outer:
    # i = rcx
    # A row i: A + i * nk
    mov rdx, rcx
    imul rdx, r15          # rdx = i * nk
    lea rdx, [r12+rdx*8]   # rdx = &A[i][0]

    # Inner loop: j from 0 to nj-1
    xor r8, r8             # r8 = j
.e_inner:
    # Compute E[i][j]
    # sum = 0
    xorpd xmm0, xmm0       # sum = 0.0

    # k loop
    mov r9, rdx            # r9 = ptr to A[i][k], initially A[i][0]
    mov r10, r13           # r10 = B base
    xor r11, r11           # r11 = k

.e_k:
    cmp r11, r15           # k < nk?
    jge .e_k_done
    # Load A[i][k]
    movsd xmm1, [r9+r11*8]
    # Load B[k][j] = B[k*nj + j] = B + k*nj + j
    mov rdx, r11
    imul rdx, rbx          # rdx = k * nj
    lea rdx, [r10+rdx*8+r8*8]  # rdx = B + k*nj + j
    movsd xmm2, [rdx]
    # sum += A[i][k] * B[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .e_k
.e_k_done:
    # Store E[i][j] = sum
    # E[i][j] = E + i*nj + j
    mov rdx, rcx
    imul rdx, rbx          # rdx = i * nj
    lea rdx, [r14+rdx*8+r8*8]  # rdx = E + i*nj + j
    movsd [rdx], xmm0

    inc r8
    cmp r8, rbx            # j < nj?
    jl .e_inner
    inc rcx
    cmp rcx, rax           # i < ni?
    jl .e_outer
.e_done:

    # ============ F = C * D ============
    # C: nj x nm, D: nm x nl, F: nj x nl
    # For i in 0..nj-1:
    #   For j in 0..nl-1:
    #     sum = 0
    #     For k in 0..nm-1:
    #       sum += C[i][k] * D[k][j]
    #     F[i][j] = sum

    mov r12, [rbp+80]      # C
    mov r13, [rbp+88]      # D
    mov r14, [rbp+72]      # F
    mov r15, [rbp-40]      # nm
    mov rbx, [rbp-32]      # nl
    mov rax, [rbp-16]      # nj

    test rax, rax
    jle .f_done

    xor rcx, rcx           # rcx = i
.f_outer:
    mov rdx, rcx
    imul rdx, r15          # rdx = i * nm
    lea rdx, [r12+rdx*8]   # rdx = &C[i][0]

    xor r8, r8             # r8 = j
.f_inner:
    xorpd xmm0, xmm0       # sum = 0.0

    mov r9, rdx            # r9 = &C[i][k]
    mov r10, r13           # r10 = D base
    xor r11, r11           # r11 = k

.f_k:
    cmp r11, r15           # k < nm?
    jge .f_k_done
    movsd xmm1, [r9+r11*8]
    mov rdx, r11
    imul rdx, rbx          # rdx = k * nl
    lea rdx, [r10+rdx*8+r8*8]  # rdx = D + k*nl + j
    movsd xmm2, [rdx]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .f_k
.f_k_done:
    mov rdx, rcx
    imul rdx, rbx          # rdx = i * nl
    lea rdx, [r14+rdx*8+r8*8]  # rdx = F + i*nl + j
    movsd [rdx], xmm0

    inc r8
    cmp r8, rbx
    jl .f_inner
    inc rcx
    cmp rcx, rax
    jl .f_outer
.f_done:

    # ============ G = E * F ============
    # E: ni x nj, F: nj x nl, G: ni x nl
    # For i in 0..ni-1:
    #   For j in 0..nl-1:
    #     sum = 0
    #     For k in 0..nj-1:
    #       sum += E[i][k] * F[k][j]
    #     G[i][j] = sum

    mov r12, [rbp-48]      # E
    mov r13, [rbp+72]      # F
    mov r14, [rbp+96]      # G
    mov r15, [rbp-16]      # nj
    mov rbx, [rbp-32]      # nl
    mov rax, [rbp-8]       # ni

    test rax, rax
    jle .g_done

    xor rcx, rcx           # rcx = i
.g_outer:
    mov rdx, rcx
    imul rdx, r15          # rdx = i * nj
    lea rdx, [r12+rdx*8]   # rdx = &E[i][0]

    xor r8, r8             # r8 = j
.g_inner:
    xorpd xmm0, xmm0       # sum = 0.0

    mov r9, rdx            # r9 = &E[i][k]
    mov r10, r13           # r10 = F base
    xor r11, r11           # r11 = k

.g_k:
    cmp r11, r15           # k < nj?
    jge .g_k_done
    movsd xmm1, [r9+r11*8]
    mov rdx, r11
    imul rdx, rbx          # rdx = k * nl
    lea rdx, [r10+rdx*8+r8*8]  # rdx = F + k*nl + j
    movsd xmm2, [rdx]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .g_k
.g_k_done:
    mov rdx, rcx
    imul rdx, rbx          # rdx = i * nl
    lea rdx, [r14+rdx*8+r8*8]  # rdx = G + i*nl + j
    movsd [rdx], xmm0

    inc r8
    cmp r8, rbx
    jl .g_inner
    inc rcx
    cmp rcx, rax
    jl .g_outer
.g_done:

    # Epilogue
    mov rsp, rbp
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

.size mm3, .-mm3
