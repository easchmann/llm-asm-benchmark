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
    # Save all parameters to the stack frame for easy access
    # Layout (rbp-relative):
    # [rbp-8]  = ni
    # [rbp-16] = nj
    # [rbp-24] = nk
    # [rbp-32] = nl
    # [rbp-40] = nm
    # [rbp-48] = E
    # [rbp+8]  = A  (original stack arg)
    # [rbp+16] = B
    # [rbp+24] = F
    # [rbp+32] = C
    # [rbp+40] = D
    # [rbp+48] = G
    #
    # We need space for 6 saved args (48 bytes) plus alignment.
    # Original args are at [rbp+8]..[rbp+48].
    # Local storage at [rbp-8]..[rbp-48] = 48 bytes.
    # Total local = 48, but we need stack alignment 16.
    # rbp is 16-aligned after push (since rsp was aligned on entry to function per ABI, 
    # and we pushed rbp). Actually, let's just allocate.
    
    # We need 48 bytes of local space for the saved parameters.
    # 48 is not a multiple of 16. 48 % 16 = 0? 48 = 3*16. Yes, it is.
    sub rsp, 48

    mov [rbp-8],  rdi      # ni
    mov [rbp-16], rsi      # nj
    mov [rbp-24], rdx      # nk
    mov [rbp-32], rcx      # nl
    mov [rbp-40], r8       # nm
    mov [rbp-48], r9       # E

    # ============ E = A * B ============
    # A: ni x nk, B: nk x nj, E: ni x nj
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
    mov rsp, rbp
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

.size mm3, .-mm3
