.globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack to 16 bytes

    # Load arguments
    mov %rdi, %rbx             # ni
    mov %rsi, %rbp             # nj
    mov %rdx, %r12             # nk
    mov %rcx, %r13             # nl
    mov %r8,  %r14             # nm

    # Load matrix pointers from stack
    mov 8(%rsp), %r15          # A    (after push/sub: offset changes, we adjust)
    # We pushed 7 items (6 regs + 8 bytes), so:
    # 8(%rsp) is the first argument (A), because original stack had return addr
    # Actually we first did pushes and sub, so new rsp points to the sub area.
    # Let's be precise:
    # At entry: [rsp] = ret addr; 8(%rsp) = A; 16(%rsp)=B; 24(%rsp)=F; 32(%rsp)=C; 40(%rsp)=D; 48(%rsp)=G.
    # We do 6 pushes (48 bytes) again, then sub 8. So now:
    # rsp+8  = A (because original ret at rsp+? ... we'll just use offsets below.

    # After pushes: rsp advanced by 7*8 = 56 bytes from original? Wait: 6 pushes = 48, sub 8 = 56.
    # So A is at 8+56=64(%rsp)? No: better to use fixed offsets after we realize.
    # Let’s compute:
    # Original: rsp0.
    # after 6 pushes: rsp0-48.
    # after sub 8: rsp0-56.
    # So A (setup) was at (rsp0+8). Now rsp = rsp0-56, so A = (rsp + 64).
    # Confirm: (rsp0-56) + 64 = rsp0+8. Yes.
    # So:
    mov 64(%rsp), %r15         # A
    mov 72(%rsp), %r14         # B   (but r14 overwritten with nm earlier, so use another reg)
    
    # We need to store all pointers securely. We'll put:
    # A -> %r15
    # B -> %r14 (we'll save nm elsewhere)
    # F -> %r13 (but we need nl also) -> better: use stack slows, but we can keep in memory.
    # Let's reload each time. For simplicity, we'll keep:
    # A, B, C, D, E, F, G in stack as is and recompute addresses in loops.
    # For code clarity, we'll load A, B, C, D, E, F, G into regs as needed.
    
    # Better approach: Since we have many regs, allocate:
    # rbx = ni, rbp = nj, r12 = nk, r13 = nl, r14 = nm.
    # r15 = A
    # Store B in 0(%rsp) temporary? We'll just reload later.
    # Let's set:
    mov %r15, %r15             # already A
    mov 72(%rsp), %r11         # B   (we'll use r11 for B)
    mov 80(%rsp), %r10         # F   (scratch for later)
    mov 88(%rsp), %r9          # C
    mov 96(%rsp), %r8          # D
    mov 104(%rsp), %rax        # G ( we'll keep in rax)
    # E is still in r9? Actually r9 was the 6th arg = E. We'll pop it from original.
    # Since we pushed, the original r9 (E) is not in any register anymore. It was passed in r9.
    # We need E = original r9. We saved it? Actually after pushing, r9 is caller-saved, but we still have it? 
    # At function entry r9 = E. We haven't modified r9 yet? We moved r8 to r14, etc. r9 still contains E.
    # So keep r9 as E.
    # So:
    # r9 = E (unchanged)
    # r15 = A
    # r11 = B
    # r10 = F (scratch)
    # r8  = C? Wait r8 was nm, we already moved it to r14. So r8 is free for pointer.
    # r8  = D? Actually from stack we loaded D into r8, but r9 was E. No clash.
    # Let's just load:
    mov 64(%rsp), %r15         # A
    mov 72(%rsp), %r11         # B
    mov 80(%rsp), %r10         # F
    mov 88(%rsp), %r8          # C
    mov 96(%rsp), %rdx         # D
    mov 104(%rsp), %rcx        # G
    # r9 still E.

    # Now compute E = A*B

    # Loop i from 0 to ni-1
    xor %rsi, %rsi             # i = 0

.outer_i_AB:
    cmp %rbx, %rsi
    jge .end_i_AB
    # rowA = A + i*nk*8
    mov %rsi, %rax
    imul %r12, %rax            # i*nk
    shl $3, %rax
    lea (%r15,%rax), %rdi      # rdi = &A[i][0]

    # rowE = E + i*nj*8
    mov %rsi, %rax
    imul %rbp, %rax            # i*nj
    shl $3, %rax
    lea (%r9,%rax), %r10       # r10 = &E[i][0]

    # vectorized over j (4 at a time)
    xor %r8d, %r8d             # j = 0
    cmp $4, %rbp
    jl .scalar_AB_tail

.vector_AB_loop:
    lea 3(%r8), %rax           # j+3
    cmp %rbp, %rax
    jge .scalar_AB_tail
    # init acc ymm0 = 0
    vxorpd %ymm0, %ymm0, %ymm0
    # k=0
    xor %ecx, %ecx             # k=0
.inner_k_AB:
    # load A[i][k] and broadcast
    movsd (%rdi,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    # address B[k][j] = B + k*nj*8 + j*8
    mov %rcx, %rax
    imul %rbp, %rax            # k*nj
    shl $3, %rax
    lea (%r11,%rax), %rdx
    lea (%rdx,%r8,8), %rdx
    vmovupd (%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    inc %rcx
    cmp %r12, %rcx
    jl .inner_k_AB
    # store to E[i][j..j+3]
    lea (%r10,%r8,8), %rax
    vmovupd %ymm0, (%rax)
    add $4, %r8
    jmp .vector_AB_loop

.scalar_AB_tail:
    # scalar remaining j
    cmp %rbp, %r8
    jge .next_i_AB
.scalar_AB_inner:
    vxorpd %xmm0, %xmm0, %xmm0
    xor %ecx, %ecx
.scalar_AB_k:
    movsd (%rdi,%rcx,8), %xmm1
    mov %rcx, %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r11,%rax), %rdx
    movsd (%rdx,%r8,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %r12, %rcx
    jl .scalar_AB_k
    movsd %xmm0, (%r10,%r8,8)
    inc %r8
    cmp %rbp, %r8
    jl .scalar_AB_inner

.next_i_AB:
    inc %rsi
    jmp .outer_i_AB
.end_i_AB:

    # Compute F = C*D
    # C is in r8, D in rdx, F in r10 (scratch), nj=rbp, nl=r13, nm=r14
    # outer j2
    xor %rsi, %rsi             # j2=0
.outer_j_CD:
    cmp %rbp, %rsi
    jge .end_j_CD
    # rowC = C + j2*nm*8
    mov %rsi, %rax
    imul %r14, %rax            # j2*nm
    shl $3, %rax
    lea (%r8,%rax), %rdi       # rdi = &C[j2][0]
    # rowF = F + j2*nl*8
    mov %rsi, %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%r10,%rax), %r11      # r11 = &F[j2][0]

    xor %r9d, %r9d             # l=0
    cmp $4, %r13
    jl .scalar_CD_tail

.vector_CD_loop:
    lea 3(%r9), %rax
    cmp %r13, %rax
    jge .scalar_CD_tail
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx             # m=0
.inner_m_CD:
    movsd (%rdi,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    mov %rcx, %rax
    imul %r13, %rax            # m*nl
    shl $3, %rax
    lea (%rdx,%rax), %r8       # &D[m][0]
    lea (%r8,%r9,8), %r8
    vmovupd (%r8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    inc %rcx
    cmp %r14, %rcx
    jl .inner_m_CD
    lea (%r11,%r9,8), %rax
    vmovupd %ymm0, (%rax)
    add $4, %r9
    jmp .vector_CD_loop

.scalar_CD_tail:
    cmp %r13, %r9
    jge .next_j_CD
.scalar_CD_inner:
    vxorpd %xmm0, %xmm0, %xmm0
    xor %ecx, %ecx
.scalar_CD_m:
    movsd (%rdi,%rcx,8), %xmm1
    mov %rcx, %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%rdx,%rax), %r8
    movsd (%r8,%r9,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %r14, %rcx
    jl .scalar_CD_m
    movsd %xmm0, (%r11,%r9,8)
    inc %r9
    cmp %r13, %r9
    jl .scalar_CD_inner

.next_j_CD:
    inc %rsi
    jmp .outer_j_CD
.end_j_CD:

    # Now G = E*F, where E is r9 (unchanged from earlier), F is r10, G is rcx (104(%rsp)), nl=r13, nj=rbp
    # We need E, F, G pointers. We have r9 = E, r10 = F, rcx = G? We loaded G into rcx earlier.
    # But rcx was used and changed. We need to reload G from stack.
    mov 104(%rsp), %rcx       # G

    # outer i
    xor %rsi, %rsi             # i=0
.outer_i_EF:
    cmp %rbx, %rsi
    jge .end_i_EF
    # rowE = E + i*nj*8
    mov %rsi, %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r9,%rax), %rdi       # rdi = &E[i][0]
    # rowG = G + i*nl*8
    mov %rsi, %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%rcx,%rax), %r11      # r11 = &G[i][0]

    xor %r8d, %r8d             # l=0
    cmp $4, %r13
    jl .scalar_EF_tail

.vector_EF_loop:
    lea 3(%r8), %rax
    cmp %r13, %rax
    jge .scalar_EF_tail
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx             # j=0
.inner_j_EF:
    movsd (%rdi,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    mov %rcx, %rax
    imul %r13, %rax            # j*nl
    shl $3, %rax
    lea (%r10,%rax), %rdx      # &F[j][0]
    lea (%rdx,%r8,8), %rdx
    vmovupd (%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    inc %rcx
    cmp %rbp, %rcx
    jl .inner_j_EF
    lea (%r11,%r8,8), %rax
    vmovupd %ymm0, (%rax)
    add $4, %r8
    jmp .vector_EF_loop

.scalar_EF_tail:
    cmp %r13, %r8
    jge .next_i_EF
.scalar_EF_inner:
    vxorpd %xmm0, %xmm0, %xmm0
    xor %ecx, %ecx
.scalar_EF_j:
    movsd (%rdi,%rcx,8), %xmm1
    mov %rcx, %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%r10,%rax), %rdx
    movsd (%rdx,%r8,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rbp, %rcx
    jl .scalar_EF_j
    movsd %xmm0, (%r11,%r8,8)
    inc %r8
    cmp %r13, %r8
    jl .scalar_EF_inner

.next_i_EF:
    inc %rsi
    jmp .outer_i_EF
.end_i_EF:

    # Epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
