.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Save nl and nm into rbx and r12 (now free to use)
    mov rbx, rcx       # rbx = nl
    mov r12, r8        # r12 = nm

    # Allocate locals: 32 bytes (4 slots)
    sub rsp, 32

    # Load matrix pointers from stack arguments
    # Stack layout after pushes and sub:
    # rsp: local0 (row_A/row_C/row_E)
    # rsp+8: local1 (row_E/row_F/row_G)
    # rsp+16: local2 (F_base)
    # rsp+24: local3 (nm)
    # rsp+32: saved r15
    # rsp+40: saved r14
    # rsp+48: saved r13
    # rsp+56: saved r12 (original)
    # rsp+64: saved rbx (original)
    # rsp+72: return address
    # rsp+80: A
    # rsp+88: B
    # rsp+96: F
    # rsp+104: C
    # rsp+112: D
    # rsp+120: G
    mov r10, [rsp+80]       # A
    mov r11, [rsp+88]       # B
    mov r10, [rsp+96]       # F_base (load into r10 first)
    mov qword [rsp+16], r10 # store F_base in local2
    mov r13, [rsp+104]      # C
    mov r14, [rsp+112]      # D
    mov r15, [rsp+120]      # G
    mov [rsp+24], r12       # save nm in local3 (r12 now free for scratch)
    # rbx holds nl
    # rdi: ni, rsi: nj, rdx: nk, r9: E

    # ============================================================
    # First multiplication: E = A * B   (ni x nk * nk x nj -> ni x nj)
    # ============================================================
    mov qword [rsp], r10       # row_A = A
    mov qword [rsp+8], r9      # row_E = E
    xor rax, rax               # i = 0
.L_i_loop1:
    cmp rax, rdi
    jge .L_i_loop1_done

    xor r12, r12               # j = 0
.L_j_loop1:
    cmp r12, rsi
    jge .L_j_loop1_done

    xorpd xmm0, xmm0           # sum = 0
    xor rcx, rcx               # k = 0
.L_k_loop1:
    cmp rcx, rdx
    jge .L_k_loop1_done

    # a = row_A[k]
    movsd xmm1, [rsp + rcx*8]
    # b = B[k*nj + j]
    mov r8, rcx
    imul r8, rsi               # r8 = k * nj
    add r8, r12                # r8 = k*nj + j
    movsd xmm2, [r11 + r8*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc rcx
    jmp .L_k_loop1
.L_k_loop1_done:
    # store sum to row_E[j]
    movsd [rsp+8 + r12*8], xmm0

    inc r12
    jmp .L_j_loop1
.L_j_loop1_done:
    # update row_A += nk*8, row_E += nj*8
    mov r8, rdx
    shl r8, 3                  # nk*8
    add qword [rsp], r8
    mov r8, rsi
    shl r8, 3                  # nj*8
    add qword [rsp+8], r8

    inc rax
    jmp .L_i_loop1
.L_i_loop1_done:

    # ============================================================
    # Second multiplication: F = C * D   (nj x nm * nm x nl -> nj x nl)
    # ============================================================
    mov rdx, [rsp+24]          # nm limit
    # nl is in rbx
    mov qword [rsp], r13       # row_C = C
    mov r10, [rsp+16]          # F_base
    mov qword [rsp+8], r10     # row_F = F_base
    xor rax, rax               # i = 0
.L_i_loop2:
    cmp rax, rsi               # nj
    jge .L_i_loop2_done

    xor r12, r12               # j = 0
.L_j_loop2:
    cmp r12, rbx               # nl
    jge .L_j_loop2_done

    xorpd xmm0, xmm0
    xor rcx, rcx               # k = 0
.L_k_loop2:
    cmp rcx, rdx               # nm
    jge .L_k_loop2_done

    # c = row_C[k]
    movsd xmm1, [rsp + rcx*8]
    # d = D[k*nl + j]
    mov r8, rcx
    imul r8, rbx               # k * nl
    add r8, r12                # k*nl + j
    movsd xmm2, [r14 + r8*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc rcx
    jmp .L_k_loop2
.L_k_loop2_done:
    movsd [rsp+8 + r12*8], xmm0

    inc r12
    jmp .L_j_loop2
.L_j_loop2_done:
    # update row_C += nm*8, row_F += nl*8
    mov r8, rdx
    shl r8, 3                  # nm*8
    add qword [rsp], r8
    mov r8, rbx
    shl r8, 3                  # nl*8
    add qword [rsp+8], r8

    inc rax
    jmp .L_i_loop2
.L_i_loop2_done:

    # ============================================================
    # Third multiplication: G = E * F   (ni x nj * nj x nl -> ni x nl)
    # ============================================================
    mov rdx, rsi               # nj limit
    # nl limit in rbx
    mov qword [rsp], r9        # row_E = E
    mov qword [rsp+8], r15     # row_G = G
    mov r10, [rsp+16]          # F_base
    xor rax, rax               # i = 0
.L_i_loop3:
    cmp rax, rdi
    jge .L_i_loop3_done

    xor r12, r12               # j = 0
.L_j_loop3:
    cmp r12, rbx               # nl
    jge .L_j_loop3_done

    xorpd xmm0, xmm0
    xor rcx, rcx               # k = 0
.L_k_loop3:
    cmp rcx, rdx               # nj
    jge .L_k_loop3_done

    # e = row_E[k]
    movsd xmm1, [rsp + rcx*8]
    # f = F[k*nl + j]
    mov r8, rcx
    imul r8, rbx               # k * nl
    add r8, r12                # k*nl + j
    movsd xmm2, [r10 + r8*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc rcx
    jmp .L_k_loop3
.L_k_loop3_done:
    movsd [rsp+8 + r12*8], xmm0

    inc r12
    jmp .L_j_loop3
.L_j_loop3_done:
    # update row_E += nj*8, row_G += nl*8
    mov r8, rdx
    shl r8, 3                  # nj*8
    add qword [rsp], r8
    mov r8, rbx
    shl r8, 3                  # nl*8
    add qword [rsp+8], r8

    inc rax
    jmp .L_i_loop3
.L_i_loop3_done:

    # ============================================================
    # Epilogue: restore callee-saved registers and return
    # ============================================================
    add rsp, 32                # deallocate locals
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
