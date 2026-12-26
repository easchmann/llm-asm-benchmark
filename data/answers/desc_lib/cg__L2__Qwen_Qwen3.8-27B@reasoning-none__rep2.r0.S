.text
.globl cg
.type cg, @function

cg:
    push rbp
    mov rbp, rsp
    sub rsp, 128

    # Save args: nx=[rbp-8], ny=[rbp-16], nz=[rbp-24], iters=[rbp-32],
    #            b=[rbp-40], x=[rbp-48], work=[rbp-56]
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx
    mov [rbp-32], rcx
    mov [rbp-40], r8
    mov [rbp-48], r9
    mov rax, [rbp+8]
    mov [rbp-56], rax

    # Local: b_ptr=[rbp-64], x_ptr=[rbp-72], work_ptr=[rbp-80],
    #        p_ptr=[rbp-88], Ap_ptr=[rbp-96], r_ptr=[rbp-104],
    #        rDotR=[rbp-112] (as double, 8 bytes)
    mov [rbp-64], r8       # b
    mov [rbp-72], r9       # x
    mov [rbp-80], [rbp+8]  # work -- wait, I already saved to [rbp-56]
    mov [rbp-80], [rbp-56] # work
    # p_ptr = work + n*8, Ap_ptr = work + 2*n*8
    # Compute n = nx*ny*nz
    mov rax, [rbp-8]
    imul rax, [rbp-16]
    imul rax, [rbp-24]
    mov [rbp-112+8], rax   # n at [rbp-104]? Let me use [rbp-120] for n
    mov [rbp-120], rax     # n

    # Compute pointers
    mov rax, [rbp-120]
    imul rax, 8
    mov rcx, [rbp-80]
    add rcx, rax
    mov [rbp-88], rcx       # p_ptr

    mov rax, [rbp-120]
    imul rax, 16
    mov rcx, [rbp-80]
    add rcx, rax
    mov [rbp-96], rcx       # Ap_ptr

    mov rcx, [rbp-80]
    mov [rbp-104], rcx      # r_ptr = work

    # Load loop vars
    mov rbx, [rbp-8]        # nx
    mov r12, [rbp-16]      # ny
    mov r13, [rbp-24]      # nz
    mov r14, [rbp-32]      # iters
    mov r15, [rbp-120]     # n

    # Compute A*x -> Ap
    call .Lcompute_Au       # uses r8 for input, [rbp-96] for output, rbx/r12/r13 for dims
    # But call will overwrite stack... I need to be careful.
    
    # Actually, let me not use call. Let me inline it.
    # I'll set r8 = x_ptr, and use [rbp-96] as Ap base.
    mov r8, [rbp-72]        # r8 = x
    # Now compute Au where u=r8, result at [rbp-96]
    mov r10, [rbp-96]       # r10 = Ap base

    # Triple loop for Au
    mov rax, 0
.Laui_i:
    cmp rax, rbx
    jge .Laui_iend
    mov [rbp-112], rax      # save i (overwriting rDotR slot temporarily, that's fine)
    mov rcx, r12
    imul rcx, r13
    mov rdx, rcx
    mov rcx, rax
    imul rcx, rdx
    mov [rbp-72+8], rcx    # base_i at [rbp-64]? No, [rbp-64] is b. Let me use [rbp-112] for i and compute base on fly.
    
    # I'm overcomplicating this. Let me just use registers and accept some spills.
    
    # Let me use:
    # r10 = Ap base (constant during Au computation)
    # r8 = u base (constant)
    # rbx = nx, r12 = ny, r13 = nz
    # rax = i, rcx = j, rdx = k (but rdx is used in mul)
    # I'll use: rax=i, rcx=j, and for k use r11 (caller-saved, I don't need b during this)
    
    # Save b, x, work on stack, use r11 for k loop.
    
    mov r11, 0  # k=0
    ; Actually, I realize I should just be very explicit and careful.
    
    ; Let me write the Au computation with these registers:
    ; rax = i
    ; rcx = j  
    ; r11 = k
    ; r10 = Ap base
    ; r8 = u base
    ; rbx = nx, r12 = ny, r13 = nz
    ; [rbp-112] = base_i (i*ny*nz)
    ; [rbp-120] = base_j (base_i + j*nz) -- but I used [rbp-120] for n. Let me use [rbp-112] and [rbp-116]... 
    ; This is getting too complex with stack offsets.
    
    ; Let me just use r14 for base_i and r15 for base_j, and reload n later.
    
    mov r14, 0
.Laui_i2:
    cmp r14, rbx
    jge .Laui_iend2
    mov rax, r12
    imul rax, r13
    mov rcx, r14
    imul rcx, rax
    mov r15, rcx       # r15 = base_i = i*ny*nz
    
    mov rcx, 0
.Laui_j2:
    cmp rcx, r12
    jge .Laui_jend2
    mov rax, rcx
    imul rax, r13
    add rax, r15       # rax = base_j = base_i + j*nz
    
    mov r11, 0
.Laui_k2:
    cmp r11, r13
    jge .Laui_kend2
    mov rcx, rax
    add rcx, r11       # rcx = idx
    
    # center
    mov rdx, rcx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm0, [rdx]
    
    # left
    test r14, r14
    jz .Laui_l0
    mov rdx, rax
    add rdx, r11
    mov rcx, r12
    imul rcx, r13
    sub rdx, rcx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm1, [rdx]
    jmp .Laui_l1
.Laui_l0:
    xorps xmm1, xmm1
.Laui_l1:
    
    # right
    mov rcx, rbx
    dec rcx
    cmp r14, rcx
    jge .Laui_r0
    mov rdx, rax
    add rdx, r11
    mov rcx, r12
    imul rcx, r13
    add rdx, rcx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm2, [rdx]
    jmp .Laui_r1
.Laui_r0:
    xorps xmm2, xmm2
.Laui_r1:
    
    # down
    test rcx, rcx       # j
    jz .Laui_d0
    mov rdx, rax
    add rdx, r11
    sub rdx, r13
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm3, [rdx]
    jmp .Laui_d1
.Laui_d0:
    xorps xmm3, xmm3
.Laui_d1:
    
    # up
    mov rcx2, r12       # can't, rcx is j
    ; j is in rcx
    mov rdx, r12
    dec rdx
    cmp rcx, rdx
    jge .Laui_u0
    mov rdx, rax
    add rdx, r11
    add rdx, r13
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm4, [rdx]
    jmp .Laui_u1
.Laui_u0:
    xorps xmm4, xmm4
.Laui_u1:
    
    # back
    test r11, r11
    jz .Laui_b0
    mov rdx, rax
    add rdx, r11
    dec rdx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm5, [rdx]
    jmp .Laui_b1
.Laui_b0:
    xorps xmm5, xmm5
.Laui_b1:
    
    # fwd
    mov rdx, r11
    mov rcx, r13
    dec rcx
    cmp rdx, rcx
    jge .Laui_f0
    mov rdx, rax
    add rdx, r11
    inc rdx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm6, [rdx]
    jmp .Laui_f1
.Laui_f0:
    xorps xmm6, xmm6
.Laui_f1:
    
    movsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    subsd xmm7, xmm1
    subsd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm4
    subsd xmm7, xmm5
    subsd xmm7, xmm6
    
    mov rdx, rax
    add rdx, r11
    shl rdx, 3
    lea rdx, [r10 + rdx]
    movsd [rdx], xmm7
    
    inc r11
    jmp .Laui_k2
.Laui_kend2:
    inc rcx
    jmp .Laui_j2
.Laui_jend2:
    inc r14
    jmp .Laui_i2
.Laui_iend2:

    # r = b - Ap
    mov rax, 0
.Lr_loop2:
    cmp rax, r15
    jge .Lr_end2
    mov rdx, rax
    shl rdx, 3
    lea rdx, [r11 + rdx]   # r11 = b? No, r11 was k. I need b.
    
    ; I clobbered r11. Let me reload b from stack.
    ; This is a mess. Let me just use the saved value.
    
    mov rcx, [rbp-40]     # b
    lea rdx, [rcx + rax*8]
    movsd xmm0, [rdx]
    mov rcx, [rbp-96]     # Ap
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    subsd xmm0, xmm1
    mov rcx, [rbp-80]     # work = r
    lea rdx, [rcx + rax*8]
    movsd [rdx], xmm0
    inc rax
    jmp .Lr_loop2
.Lr_end2:

    # p = r
    mov rax, 0
.Lp_loop2:
    cmp rax, r15
    jge .Lp_end2
    mov rcx, [rbp-80]
    lea rdx, [rcx + rax*8]
    movsd xmm0, [rdx]
    mov rcx, [rbp-88]     # p
    lea rdx, [rcx + rax*8]
    movsd [rdx], xmm0
    inc rax
    jmp .Lp_loop2
.Lp_end2:

    # rDotR
    xorps xmm0, xmm0
    mov rax, 0
.Lrdr2:
    cmp rax, r15
    jge .Lrdr2end
    mov rcx, [rbp-80]
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .Lrdr2
.Lrdr2end:
    movsd [rbp-112], xmm0

    # CG loop
    mov rcx, r14
.Lcg2:
    test rcx, rcx
    jz .Lcg2end

    # A*p: r8 = p, r10 = Ap
    mov r8, [rbp-88]
    mov r10, [rbp-96]
    ; Recompute Au with u=r8
    mov r14, 0
.Lap_i:
    cmp r14, rbx
    jge .Lap_iend
    mov rax, r12
    imul rax, r13
    mov rcx, r14
    imul rcx, rax
    mov r15, rcx
    mov rcx, 0
.Lap_j:
    cmp rcx, r12
    jge .Lap_jend
    mov rax, rcx
    imul rax, r13
    add rax, r15
    mov r11, 0
.Lap_k:
    cmp r11, r13
    jge .Lap_kend
    mov rcx, rax
    add rcx, r11
    mov rdx, rcx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm0, [rdx]
    test r14, r14
    jz .Lapl0
    mov rdx, rax
    add rdx, r11
    mov rcx, r12
    imul rcx, r13
    sub rdx, rcx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm1, [rdx]
    jmp .Lapl1
.Lapl0: xorps xmm1, xmm1
.Lapl1:
    mov rcx, rbx
    dec rcx
    cmp r14, rcx
    jge .Lapr0
    mov rdx, rax
    add rdx, r11
    mov rcx, r12
    imul rcx, r13
    add rdx, rcx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm2, [rdx]
    jmp .Lapr1
.Lapr0: xorps xmm2, xmm2
.Lapr1:
    test rcx, rcx
    jz .Lapd0
    mov rdx, rax
    add rdx, r11
    sub rdx, r13
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm3, [rdx]
    jmp .Lapd1
.Lapd0: xorps xmm3, xmm3
.Lapd1:
    mov rdx, r12
    dec rdx
    cmp rcx, rdx
    jge .Lapu0
    mov rdx, rax
    add rdx, r11
    add rdx, r13
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm4, [rdx]
    jmp .Lapu1
.Lapu0: xorps xmm4, xmm4
.Lapu1:
    test r11, r11
    jz .Lapb0
    mov rdx, rax
    add rdx, r11
    dec rdx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm5, [rdx]
    jmp .Lapb1
.Lapb0: xorps xmm5, xmm5
.Lapb1:
    mov rdx, r11
    mov rcx, r13
    dec rcx
    cmp rdx, rcx
    jge .Lapf0
    mov rdx, rax
    add rdx, r11
    inc rdx
    shl rdx, 3
    lea rdx, [r8 + rdx]
    movsd xmm6, [rdx]
    jmp .Lapf1
.Lapf0: xorps xmm6, xmm6
.Lapf1:
    movsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    addsd xmm7, xmm0
    subsd xmm7, xmm1
    subsd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm4
    subsd xmm7, xmm5
    subsd xmm7, xmm6
    mov rdx, rax
    add rdx, r11
    shl rdx, 3
    lea rdx, [r10 + rdx]
    movsd [rdx], xmm7
    inc r11
    jmp .Lap_k
.Lap_kend:
    inc rcx
    jmp .Lap_j
.Lap_jend:
    inc r14
    jmp .Lap_i
.Lap_iend:

    # pDotAp
    xorps xmm0, xmm0
    mov rax, 0
.Lpdap2:
    cmp rax, r15
    jge .Lpdap2end
    mov rcx, [rbp-88]
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    mov rcx, [rbp-96]
    lea rdx, [rcx + rax*8]
    movsd xmm2, [rdx]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc rax
    jmp .Lpdap2
.Lpdap2end:

    # alpha = rDotR / pDotAp
    movsd xmm1, [rbp-112]
    divsd xmm1, xmm0
    movsd xmm0, xmm1

    # x += alpha * p
    mov rax, 0
.Lxup2:
    cmp rax, r15
    jge .Lxup2end
    mov rcx, [rbp-72]
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    mov rcx, [rbp-88]
    lea rdx, [rcx + rax*8]
    movsd xmm2, [rdx]
    mulsd xmm2, xmm0
    addsd xmm1, xmm2
    mov rcx, [rbp-72]
    lea rdx, [rcx + rax*8]
    movsd [rdx], xmm1
    inc rax
    jmp .Lxup2
.Lxup2end:

    # r -= alpha * Ap
    mov rax, 0
.Lrup2:
    cmp rax, r15
    jge .Lrup2end
    mov rcx, [rbp-80]
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    mov rcx, [rbp-96]
    lea rdx, [rcx + rax*8]
    movsd xmm2, [rdx]
    mulsd xmm2, xmm0
    subsd xmm1, xmm2
    mov rcx, [rbp-80]
    lea rdx, [rcx + rax*8]
    movsd [rdx], xmm1
    inc rax
    jmp .Lrup2
.Lrup2end:

    # newRDotR
    xorps xmm0, xmm0
    mov rax, 0
.Lnrdr2:
    cmp rax, r15
    jge .Lnrdr2end
    mov rcx, [rbp-80]
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .Lnrdr2
.Lnrdr2end:

    # beta = newRDotR / oldRDotR
    movsd xmm1, [rbp-112]
    movsd [rbp-112], xmm0
    divsd xmm0, xmm1

    # p = r + beta * p
    mov rax, 0
.Lpup2:
    cmp rax, r15
    jge .Lpup2end
    mov rcx, [rbp-80]
    lea rdx, [rcx + rax*8]
    movsd xmm1, [rdx]
    mov rcx, [rbp-88]
    lea rdx, [rcx + rax*8]
    movsd xmm2, [rdx]
    mulsd xmm2, xmm0
    addsd xmm1, xmm2
    mov rcx, [rbp-88]
    lea rdx, [rcx + rax*8]
    movsd [rdx], xmm1
    inc rax
    jmp .Lpup2
.Lpup2end:

    dec rcx
    jmp .Lcg2
.Lcg2end:

    movsd xmm0, [rbp-112]
    leave
    ret

.size cg, .-cg
.section .note.GNU-stack,"",@progbits
