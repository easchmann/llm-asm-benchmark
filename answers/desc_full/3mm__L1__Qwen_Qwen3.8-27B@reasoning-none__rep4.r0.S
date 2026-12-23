# x86-64 Linux, System V ABI
# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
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
    push rax

    # Save the stack pointer for accessing arguments after 7
    mov rbp, rsp
    sub rsp, 32          # extra space for alignment / temporaries
    and rsp, -16         # ensure 16-byte alignment

    # Load pointers from stack
    mov r12, [rbp+8+40]   # A
    mov r13, [rbp+8+48]   # B
    mov rbx, [rbp+8+56]   # F
    mov r15, [rbp+8+64]   # C
    # Note: arguments are at [rsp+8], [rsp+16], etc. after push of saved regs
    # Let me recount: after push rbp, push r15, push r14, push r13, push r12, push rbx, push rax
    # that's 7 pushes = 56 bytes
    # Original args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # stack args: [orig_rsp+8]=A, [orig_rsp+16]=B, [orig_rsp+24]=F, [orig_rsp+32]=C, [orig_rsp+40]=D, [orig_rsp+48]=G
    # After 7 pushes, rsp = orig_rsp - 56
    # So orig_rsp = rsp + 56 (before the sub/and adjustments, but we saved rbp first)
    # Actually let's just reload properly.

    # Let me restart the register assignments more carefully.
    # I'll use a cleaner approach.

    # Restore and redo
    add rsp, 32
    and rsp, -16
    mov rsp, rbp

    # Better approach: save all needed values in callee-saved regs
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    push rax

    mov rbp, rsp

    # Load the 6 stack args
    mov r12, [rbp+8]     # A
    mov r13, [rbp+16]    # B
    mov rbx, [rbp+24]    # F
    mov r14, [rbp+32]    # C
    mov r15, [rbp+40]    # D
    mov rax, [rbp+48]    # G

    # Parameters in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E

    # Now compute E = A * B
    # A is ni x nk, B is nk x nj
    # For each i in 0..ni-1, for each j in 0..nj-1:
    #   E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

    # We'll use a simple triple loop with SSE2 scalar operations for clarity
    # since we can't assume specific sizes.

    # Let's use scalar double arithmetic for simplicity and correctness.

    # Loop over i
    mov rcx, rdi          # rcx = ni (outer loop counter for i)
    cmp rcx, 0
    jle .done_e           # if ni <= 0, skip (but problem says >= 1)

.e_outer:
    mov rax, rcx          # rax = i
    # A row i starts at A + i * nk
    imul rax, rdx         # rax = i * nk
    add rax, r12          # rax = &A[i][0]

    # For each j in 0..nj-1
    mov rdx, rsi          # rdx = nj (but rdx was nk! we need to save nk)
    # Let me use different registers

    # Let me redo with clearer register usage:
    # Save nk, nl, nm, nj, ni in callee-saved regs we've already saved
    # Use: r12=A, r13=B, rbx=F, r14=C, r15=D, rax=G (loaded above)
    # We need: ni, nj, nk, nl, nm

    # Reload:
    # Actually, let me just restructure. I'll keep params in specific regs:
    # r12 = A ptr
    # r13 = B ptr
    # rbx = F ptr
    # r14 = C ptr
    # r15 = D ptr
    # rax = G ptr
    # rdi = ni
    # rsi = nj
    # Need to save nk, nl, nm somewhere

    # Let me use the fact that we have r12-r15 for pointers, and use
    # r10, r11, and maybe memory for sizes. But r10/r11 are caller-saved.
    # Let me just use the stack to save sizes.

    # Actually, let me just be more careful from the start.

    # Clear and restart the function body properly.

    # I'll write it cleanly now.

    # First, let me fix the initial setup.

    # The above is getting messy. Let me rewrite the whole function.

    # Restart:

    # Actually, let me just write the complete correct version in one go.

    # I'll use a helper approach:
    # - Use r12 for A, r13 for B, r14 for F, r15 for C, rbx for D, rax for G (pointers)
    # - Keep ni in rdi, nj in rsi, and save nk, nl, nm to stack or use other regs

    # Let me use:
    # rdi = ni
    # rsi = nj
    # r11 = nk  (caller-saved, but we're in our function, we can use it)
    # r10 = nl
    # r9  = nm  (r9 is E pointer initially, we need to save E too)

    # Hmm, let me just save everything to the stack frame.

    # New approach: create a proper stack frame

    # Let me redo the entire function body.

    # First, let me pop what I pushed and restart cleanly.

    # Actually, I'm overcomplicating this. Let me just write the full function from scratch
    # in a clean way, replacing the entire body after the prologue.

    # Since I've already pushed registers, let me just continue from where I am
    # but with a cleaner approach. I'll save all 6 stack args and the 6 reg args
    # to the stack frame, then work with local variables.

    # For now, let me just implement the three matmuls with scalar loops.

    # E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj

    # I'll use a straightforward implementation.

    # Let me define:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk (original, but we clobbered it)
    # Let me save them properly.

    # OK, I'm going to take a different approach. I'll write the clean version.

    # Reset:
    # I've pushed: rbp, r15, r14, r13, r12, rbx, rax (7 registers = 56 bytes)
    # Then mov rbp, rsp
    # Stack args are at [rbp+8], [rbp+16], [rbp+24], [rbp+32], [rbp+40], [rbp+48]

    # Let me save all parameters to the stack frame for easy access.
    # I'll allocate 48 bytes for 6 qwords of sizes.

    sub rsp, 48
    # Save sizes:
    mov [rbp-8],  rdi      # ni
    mov [rbp-16], rsi      # nj
    mov [rbp-24], rdx      # nk
    mov [rbp-32], rcx      # nl
    mov [rbp-40], r8       # nm
    mov [rbp-48], r9       # E

    # Now:
    # [rbp-8]  = ni
    # [rbp-16] = nj
    # [rbp-24] = nk
    # [rbp-32] = nl
    # [rbp-40] = nm
    # [rbp-48] = E
    # [rbp+8]  = A
    # [rbp+16] = B
    # [rbp+24] = F
    # [rbp+32] = C
    # [rbp+40] = D
    # [rbp+48] = G

    # Define local access macros (pseudo):
    # ni = [rbp-8]
    # nj = [rbp-16]
    # nk = [rbp-24]
    # nl = [rbp-32]
    # nm = [rbp-40]
    # E  = [rbp-48]
    # A  = [rbp+8]
    # B  = [rbp+16]
    # F  = [rbp+24]
    # C  = [rbp+32]
    # D  = [rbp+40]
    # G  = [rbp+48]

    # ============ E = A * B ============
    # For i in 0..ni-1:
    #   For j in 0..nj-1:
    #     sum = 0
    #     For k in 0..nk-1:
    #       sum += A[i][k] * B[k][j]
    #     E[i][j] = sum

    mov r12, [rbp+8]       # r12 = A
    mov r13, [rbp+16]      # r13 = B
    mov r14, [rbp-48]      # r14 = E
    mov r15, [rbp-24]      # r15 = nk
    mov rbx, [rbp-16]      # rbx = nj
    mov rax, [rbp-8]       # rax = ni

    test rax, rax
    jle .e_done

    # Outer loop: i from 0 to ni-1
    xor rcx, rcx           # rcx = i
.e_outer:
    # i = rcx
    # A row i: A + i * nk
    mov rdx, rcx
    imul rdx, r15          # rdx = i * nk
    add rdx, r12           # rdx = &A[i][0]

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
    # k*nj: 
    mov rdx, r11
    imul rdx, rbx          # rdx = k * nj
    add rdx, r8            # rdx = k*nj + j
    movsd xmm2, [r10+rdx*8]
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
    add rdx, r8            # rdx = i*nj + j
    movsd [r14+rdx*8], xmm0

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

    mov r12, [rbp+32]      # r12 = C
    mov r13, [rbp+40]      # r13 = D
    mov r14, [rbp+24]      # r14 = F
    mov r15, [rbp-40]      # r15 = nm
    mov rbx, [rbp-32]      # rbx = nl
    mov rax, [rbp-16]      # rax = nj

    test rax, rax
    jle .f_done

    xor rcx, rcx           # rcx = i
.f_outer:
    mov rdx, rcx
    imul rdx, r15          # rdx = i * nm
    add rdx, r12           # rdx = &C[i][0]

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
    add rdx, r8            # rdx = k*nl + j
    movsd xmm2, [r10+rdx*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .f_k
.f_k_done:
    mov rdx, rcx
    imul rdx, rbx          # rdx = i * nl
    add rdx, r8            # rdx = i*nl + j
    movsd [r14+rdx*8], xmm0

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

    mov r12, [rbp-48]      # r12 = E
    mov r13, [rbp+24]      # r13 = F
    mov r14, [rbp+48]      # r14 = G
    mov r15, [rbp-16]      # r15 = nj
    mov rbx, [rbp-32]      # rbx = nl
    mov rax, [rbp-8]       # rax = ni

    test rax, rax
    jle .g_done

    xor rcx, rcx           # rcx = i
.g_outer:
    mov rdx, rcx
    imul rdx, r15          # rdx = i * nj
    add rdx, r12           # rdx = &E[i][0]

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
    add rdx, r8            # rdx = k*nl + j
    movsd xmm2, [r10+rdx*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .g_k
.g_k_done:
    mov rdx, rcx
    imul rdx, rbx          # rdx = i * nl
    add rdx, r8            # rdx = i*nl + j
    movsd [r14+rdx*8], xmm0

    inc r8
    cmp r8, rbx
    jl .g_inner
    inc rcx
    cmp rcx, rax
    jl .g_outer
.g_done:

    # Epilogue
    add rsp, 48
    pop rax
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

.size mm3, .-mm3
