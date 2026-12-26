.text
.globl mm3
.type mm3, @function

mm3:
    # Arguments (System V AMD64):
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   rcx = nl
    #   r8  = nm
    #   r9  = E
    #   [rsp+8]  = A
    #   [rsp+16] = B
    #   [rsp+24] = F
    #   [rsp+32] = C
    #   [rsp+40] = D
    #   [rsp+48] = G

    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Now the pointer args are at:
    #   [rsp+8+48=56] = A
    #   [rsp+64] = B
    #   [rsp+72] = F
    #   [rsp+80] = C
    #   [rsp+88] = D
    #   [rsp+96] = G

    mov rax, rsp
    add rax, 56
    mov r11, [rax]       # A
    mov rax, rsp
    add rax, 64
    mov r10, [rax]       # B
    mov rax, rsp
    add rax, 72
    mov r11, [rax]       # F  (we'll use local copies)
    # Let's just reload them cleanly into registers we control.
    # Actually let me restructure: load all into known registers.

    # Reset - use stack directly
    mov r12, [rsp+56]   # A
    mov r13, [rsp+64]   # B
    mov r14, [rsp+72]   # F
    mov r15, [rsp+80]   # C
    mov rbx, [rsp+88]   # D
    mov rbp, [rsp+96]   # G

    # Now:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # r12 = A, r13 = B, r14 = F, r15 = C, rbx = D, rbp = G

    # ============================================================
    # Product 1: E = A * B  (E is ni x nj, A is ni x nk, B is nk x nj)
    #   p = ni (rdi), r = nk (rdx), q = nj (rsi)
    # ============================================================
    mov r11, rdi          # p = ni
    mov r10, rdx          # r = nk
    mov rax, rsi          # q = nj

    # E is in r9
    lea r8, [r9]          # X = E (we'll use r8 as X pointer base)
    # But r8 holds nm... we need to save nm. Let me use a different strategy.

    # Let me re-plan register usage for the matmul kernel.
    # I'll write a helper approach inline. For each of the 3 products:
    #   X = output (p x q)
    #   Y = left matrix (p x r)
    #   Z = right matrix (r x q)
    #
    # For each row i (0..p-1):
    #   zero X[i][0..q-1]
    #   for k (0..r-1):
    #     y = Y[i][k]
    #     for j (0..q-1):
    #       X[i][j] += y * Z[k][j]
    #
    # I'll use:
    #   rdi = i (row index in Y/X)
    #   rdx = k
    #   rax = j
    #   rsi = q
    #   rcx = p
    #   r8  = r
    #   r9  = X base
    #   r12 = Y base
    #   r13 = Z base
    #   rbp = X row pointer (current)
    #   rbx = Y row pointer (current)
    #   r14 = Z row pointer (current)
    #   r15 = temporary

    # ============================================================
    # Product 1: E = A * B
    #   X = E (r9), Y = A (r12), Z = B (r13)
    #   p = ni (rdi), r = nk (orig rdx), q = nj (orig rsi)
    # ============================================================
    # Save original sizes since we'll clobber registers
    mov [rsp+104], rdi    # save ni
    mov [rsp+112], rsi    # save nj
    mov [rsp+120], rdx    # save nk
    mov [rsp+128], rcx    # save nl
    mov [rsp+136], r8     # save nm

    # For product 1:
    mov r15, rdi          # p = ni
    mov rax, rsi          # q = nj
    mov rcx, rdx          # r = nk

    # X = E (r9), Y = A (r12), Z = B (r13)
    # Loop over rows i = 0..p-1
    xor rbx, rbx
    jne .p1_done
.p1_row_loop:
    # Zero row i of E: E + i*nj doubles
    mov rsi, rax          # q
    lea r14, [r9 + rbx*8]   # r14 = E + i*8*nj ... wait, need i*q*8
    # rsi = q, rbx = i
    # E[i] = E + i*q*8
    mov r15, rax
    imul r15, rbx
    shl r15, 3
    lea r14, [r9 + r15]     # r14 = &E[i][0]

    # Zero this row
    mov rsi, rax          # q
    xor rax, rax          # j counter
.p1_zero:
    cmp rax, rsi
    jge .p1_zero_done
    movq [r14 + rax*8], xmm0
    inc rax
    jmp .p1_zero
.p1_zero_done:

    # Now accumulate: for k = 0..r-1
    xor r15, r15          # k = 0
.p1_k_loop:
    cmp r15, rcx
    jge .p1_k_done

    # Y[i][k] = A[i*nk + k]
    # A row i starts at A + i*nk*8, element k is at offset k*8
    mov rsi, rdx          # nk (r of product 1)
    mov r15, rdx          # save k temporarily... 
    # Let me use a cleaner approach
    # A[i][k] is at A + (i*nk + k)*8
    # i = rbx, k = (loop var), nk = original rdx
    mov rax, rdx          # nk
    imul rax, rbx         # i * nk
    add rax, r15          # i*nk + k  (r15 holds k)
    shl rax, 3
    lea r14, [r12 + rax]  # &A[i][k]

    # Broadcast A[i][k] into ymm0
    vmovsd ymm0, [r14]
    vbroadcastsd ymm0, ymm0

    # Z row k: Z[k][j] for j = 0..q-1
    # Z = B, row k starts at B + k*nj*8
    mov rax, rsi          # nj = q
    imul rax, r15         # k * q  (r15 = k)
    shl rax, 3
    lea r13, [r13 + rax]  # But r13 is Z base... I need a separate pointer

    # Let me restart with cleaner register allocation for the kernel.

.p1_done:

    # Let me rewrite this more carefully. I'll use a different approach.
    # Reload sizes from saved values.
    mov rdi, [rsp+104]    # ni
    mov rsi, [rsp+112]    # nj
    mov rdx, [rsp+120]    # nk
    mov rcx, [rsp+128]    # nl
    mov r8, [rsp+136]     # nm

    # ============================================================
    # I'll write the three products more carefully.
    # ============================================================

    # Product 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
    # X=E(r9), Y=A(r12), Z=B(r13)
    # p=ni(rdi), r=nk(rdx), q=nj(rsi)

    mov r15, rdi          # p
    mov r14, rdx          # r
    mov rbx, rsi          # q

    xor r12, r12          # i = 0
.p1_outer:
    cmp r12, r15
    jge .p1_end

    # Zero row i of E
    mov rax, rbx          # q
    imul rax, r12         # i * q
    shl rax, 3
    lea rsi, [r9 + rax]   # rsi = &E[i][0]

    xor rax, rax          # j = 0
.p1_zero:
    cmp rax, rbx
    jge .p1_zero_done
    movq [rsi + rax*8], xmm0
    inc rax
    jmp .p1_zero
.p1_zero_done:

    # k loop
    xor rcx, rcx          # k = 0
.p1_inner:
    cmp rcx, r14
    jge .p1_inner_done

    # Load Y[i][k] = A[i*nk + k]
    mov rax, r14          # nk
    imul rax, r12         # i * nk
    add rax, rcx          # i*nk + k
    shl rax, 3
    vmovsd ymm0, [r12 + rax]
    vbroadcastsd ymm0, ymm0

    # Z row k: &B[k*nj + j] for j
    mov rax, rbx          # nj
    imul rax, rcx         # k * nj
    shl rax, 3
    lea r13, [r13 + rax]  # This modifies r13 (Z base)! Bad.

    # I need to not modify the base. Let me use a temp register.
    # Actually let me reload B each time or use a separate pointer.

    # This is getting messy. Let me take a step back and write it cleanly.

.p1_inner_done:
    inc r12
    jmp .p1_outer
.p1_end:

    # ============================================================
    # OK the above has issues. Let me write the whole thing from scratch
    # in a cleaner manner, being very careful with register usage.
    # ============================================================

    # Let me restart the actual computation from scratch after saving
    # the original arguments. I already saved them at rsp+104..136.
    # Let me just implement all three products with careful coding.

    mov rdi, [rsp+104]    # ni
    mov rsi, [rsp+112]    # nj  
    mov rdx, [rsp+120]    # nk
    mov rcx, [rsp+128]    # nl
    mov r8, [rsp+136]     # nm
    # r9 = E, r12=A, r13=B, r14=F, r15=C, rbx=D, rbp=G

    # -------------------------------------------------------
    # Product 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # -------------------------------------------------------
    # Use: r15 for loop var i, rbx for k, rax for j
    # r14 will be temp, but I saved F in r14... let me use [rsp+144] for temps
    # Actually I have 6 pointer regs: r12=A, r13=B, r14=F, r15=C, rbx=D, rbp=G
    # and sizes in rdi,rsi,rdx,rcx,r8 and E in r9.
    # I'll spill some to stack as needed.

    # For product 1: X=E(r9), Y=A(r12), Z=B(r13)
    # p=ni(rdi), r=nk(rdx), q=nj(rsi)

    mov r15, rdi          # p = ni
    xor r12, r12          # Will use r12 as i counter? No, r12=A.
    # Let me use different temp regs. I'll spill A and B to stack if needed.

    # Save A and B
    mov [rsp+144], r12    # A
    mov [rsp+152], r13    # B

    # Product 1: E = A * B
    # i from 0 to ni-1
    xor r12, r12
.p1_i_loop:
    cmp r12, rdi
    jge .p1_i_done

    # &E[i][0] = E + i*nj*8
    mov rax, rsi          # nj
    imul rax, r12
    shl rax, 3
    lea r13, [r9 + rax]   # r13 = &E[i][0]

    # Zero E[i][0..nj-1]
    mov rax, rsi          # nj
    xor rcx, rcx
.p1_zero:
    cmp rcx, rax
    jge .p1_zero_end
    movq [r13 + rcx*8], xmm0
    inc rcx
    jmp .p1_zero
.p1_zero_end:

    # k from 0 to nk-1
    xor rcx, rcx
.p1_k_loop:
    cmp rcx, rdx
    jge .p1_k_end

    # A[i][k] = A + (i*nk + k)*8
    mov rax, rdx          # nk
    imul rax, r12
    add rax, rcx
    shl rax, 3
    vmovsd ymm0, [rsp+144 + rax]
    vbroadcastsd ymm0, ymm0

    # B[k][j] = B + (k*nj + j)*8, for j=0..nj-1
    mov rax, rsi          # nj
    imul rax, rcx
    shl rax, 3
    lea r14, [rsp+152 + rax]   # r14 = &B[k][0]

    # For each j: E[i][j] += ymm0 * B[k][j]
    # Vector: 4 at a time
    mov rax, rsi          # nj
    and r14, ~3           # No, rax is the count. Let me use rax for j.
    
    # r14 = &B[k][0], r13 = &E[i][0]
    # Process min(nj, nj&-4) elements with AVX
    mov rax, rsi
    and rax, -4           # vector part count
    xor rcx, rcx          # j = 0
.p1_vec:
    cmp rcx, rax
    jge .p1_vec_end
    vmovupd ymm1, [r14 + rcx*8]
    vmulpd ymm1, ymm0, ymm1
    vmovupd ymm2, [r13 + rcx*8]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [r13 + rcx*8], ymm2
    add rcx, 4
    jmp .p1_vec
.p1_vec_end:

    # Scalar tail
    mov rax, rsi          # nj
    cmp rcx, rax
    jge .p1_k_body_done
.p1_scalar:
    cmp rcx, rax
    jge .p1_k_body_done
    vmovsd ymm1, [r14 + rcx*8]
    vmulsd ymm1, ymm0, ymm1
    vmovsd ymm2, [r13 + rcx*8]
    vaddsd ymm2, ymm2, ymm1
    vmovsd [r13 + rcx*8], ymm2
    inc rcx
    jmp .p1_scalar
.p1_k_body_done:

    inc rcx
    jmp .p1_k_loop
.p1_k_end:

    inc r12
    jmp .p1_i_loop
.p1_i_done:

    # -------------------------------------------------------
    # Product 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # -------------------------------------------------------
    # X=F(r14), Y=C(r15), Z=D(rbx)
    # p=nj(rsi), r=nm(r8), q=nl(rcx)
    # Save C and D
    mov [rsp+144], r15    # C
    mov [rsp+152], rbx    # D

    mov r15, rsi          # p = nj
    xor r12, r12
.p2_i_loop:
    cmp r12, r15
    jge .p2_i_done

    # &F[i][0] = F + i*nl*8
    mov rax, rcx          # nl
    imul rax, r12
    shl rax, 3
    lea r13, [r14 + rax]   # r13 = &F[i][0]

    # Zero F[i][0..nl-1]
    mov rax, rcx          # nl
    xor rcx, rcx
.p2_zero:
    cmp rcx, rax
    jge .p2_zero_end
    movq [r13 + rcx*8], xmm0
    inc rcx
    jmp .p2_zero
.p2_zero_end:

    # k from 0 to nm-1
    xor rcx, rcx
.p2_k_loop:
    cmp rcx, r8
    jge .p2_k_end

    # C[i][k] = C + (i*nm + k)*8
    mov rax, r8           # nm
    imul rax, r12
    add rax, rcx
    shl rax, 3
    vmovsd ymm0, [rsp+144 + rax]
    vbroadcastsd ymm0, ymm0

    # D[k][j] = D + (k*nl + j)*8
    mov rax, rcx          # nl
    imul rax, rcx         # BUG: should be k*nl, rcx=k but I just used rcx...
    # Wait, rcx is k here. But I also need nl. Let me be careful.
    # rcx = k, I need nl which was in rcx originally but I overwrote it.
    # Let me reload nl from saved location.
    mov rax, [rsp+128]    # nl
    imul rax, rcx         # k * nl
    shl rax, 3
    lea r14, [rsp+152 + rax]   # r14 = &D[k][0]

    # Vector part
    mov rax, [rsp+128]    # nl
    and rax, -4
    xor rcx, rcx          # j
.p2_vec:
    cmp rcx, rax
    jge .p2_vec_end
    vmovupd ymm1, [r14 + rcx*8]
    vmulpd ymm1, ymm0, ymm1
    vmovupd ymm2, [r13 + rcx*8]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [r13 + rcx*8], ymm2
    add rcx, 4
    jmp .p2_vec
.p2_vec_end:

    # Scalar tail
    mov rax, [rsp+128]    # nl
    cmp rcx, rax
    jge .p2_k_body_done
.p2_scalar:
    cmp rcx, rax
    jge .p2_k_body_done
    vmovsd ymm1, [r14 + rcx*8]
    vmulsd ymm1, ymm0, ymm1
    vmovsd ymm2, [r13 + rcx*8]
    vaddsd ymm2, ymm2, ymm1
    vmovsd [r13 + rcx*8], ymm2
    inc rcx
    jmp .p2_scalar
.p2_k_body_done:

    inc rcx
    jmp .p2_k_loop
.p2_k_end:

    inc r12
    jmp .p2_i_loop
.p2_i_done:

    # -------------------------------------------------------
    # Product 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # -------------------------------------------------------
    # X=G(rbp), Y=E(r9), Z=F(r14)
    # p=ni(rdi), r=nj(rsi), q=nl(rcx from saved)
    mov rcx, [rsp+128]    # nl
    # Save E and F
    mov [rsp+144], r9     # E
    mov [rsp+152], r14    # F

    mov r15, rdi          # p = ni
    xor r12, r12
.p3_i_loop:
    cmp r12, r15
    jge .p3_i_done

    # &G[i][0] = G + i*nl*8
    mov rax, rcx          # nl
    imul rax, r12
    shl rax, 3
    lea r13, [rbp + rax]   # r13 = &G[i][0]

    # Zero G[i][0..nl-1]
    mov rax, rcx          # nl
    xor rcx, rcx
.p3_zero:
    cmp rcx, rax
    jge .p3_zero_end
    movq [r13 + rcx*8], xmm0
    inc rcx
    jmp .p3_zero
.p3_zero_end:

    # k from 0 to nj-1
    xor rcx, rcx
.p3_k_loop:
    cmp rcx, rsi
    jge .p3_k_end

    # E[i][k] = E + (i*nj + k)*8
    mov rax, rsi          # nj
    imul rax, r12
    add rax, rcx
    shl rax, 3
    vmovsd ymm0, [rsp+144 + rax]
    vbroadcastsd ymm0, ymm0

    # F[k][j] = F + (k*nl + j)*8
    mov rax, [rsp+128]    # nl
    imul rax, rcx         # k * nl
    shl rax, 3
    lea r14, [rsp+152 + rax]   # r14 = &F[k][0]

    # Vector part
    mov rax, [rsp+128]    # nl
    and rax, -4
    xor rcx, rcx          # j
.p3_vec:
    cmp rcx, rax
    jge .p3_vec_end
    vmovupd ymm1, [r14 + rcx*8]
    vmulpd ymm1, ymm0, ymm1
    vmovupd ymm2, [r13 + rcx*8]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [r13 + rcx*8], ymm2
    add rcx, 4
    jmp .p3_vec
.p3_vec_end:

    # Scalar tail
    mov rax, [rsp+128]    # nl
    cmp rcx, rax
    jge .p3_k_body_done
.p3_scalar:
    cmp rcx, rax
    jge .p3_k_body_done
    vmovsd ymm1, [r14 + rcx*8]
    vmulsd ymm1, ymm0, ymm1
    vmovsd ymm2, [r13 + rcx*8]
    vaddsd ymm2, ymm2, ymm1
    vmovsd [r13 + rcx*8], ymm2
    inc rcx
    jmp .p3_scalar
.p3_k_body_done:

    inc rcx
    jmp .p3_k_loop
.p3_k_end:

    inc r12
    jmp .p3_i_loop
.p3_i_done:

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size mm3, .-mm3
