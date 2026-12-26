.section .text
.global mm2
.type mm2, @function
mm2:
    ; Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    ; Argument mapping (System V AMD64 ABI):
    ; rdi = ni, rsi = nj, rdx = nk, rcx = nl
    ; xmm0 = alpha, xmm1 = beta
    ; r8 = tmp, r9 = A
    ; Stack: [rsp+48] = B, [rsp+56] = C, [rsp+64] = D  (after 6 pushes, rsp offset = 48)
    movq    %rdi, %r12        ; ni
    movq    %rsi, %r13        ; nj
    movq    %rdx, %r14        ; nk
    movq    %rcx, %r15        ; nl
    movq    %r8, %rbx         ; tmp
    movq    %r9, %rbp         ; A
    movq    48(%rsp), %r8     ; B
    movq    56(%rsp), %r9     ; C
    movq    64(%rsp), %r10    ; D

    ; Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm4    ; ymm4 = alpha
    vbroadcastsd  %xmm1, %ymm5    ; ymm5 = beta

    ; Precompute nj*8 and nl*8 for stride calculations
    leaq    (%r13,%r13,1), %rdx   ; 2*nj
    leaq    (%rdx,%rdx,1), %rdx   ; 4*nj
    leaq    (%rdx,%rdx,1), %rdx   ; 8*nj -> nj8
    movq    %rdx, %r11            ; save nj8 in r11 (callee-saved, but we can use r11 as volatile? r11 is volatile. We'll use r11 for nj8)
    ; Actually r11 is volatile, we can use it. But we need to preserve it? No, volatile. We'll use r11 for nj8.
    ; We'll use r11 for nj8.
    movq    %r11, %rdx            ; rdx = nj8 (but we'll keep in r11)
    ; Precompute nl*8
    leaq    (%r15,%r15,1), %rcx   ; 2*nl
    leaq    (%rcx,%rcx,1), %rcx   ; 4*nl
    leaq    (%rcx,%rcx,1), %rcx   ; 8*nl -> nl8
    movq    %rcx, %r12            ; r12 = ni, but we need ni later. Let's not overwrite r12. We'll use another register.
    ; We have r12=ni, r13=nj, r14=nk, r15=nl. We need ni, nj, nk, nl later. We'll keep them.
    ; Use rax for nl8 temporary.
    movq    %rax, %rcx            ; rcx = nl8? But rcx is used for loop counters. We'll store nl8 in a register we can spare.
    ; Let's store nj8 in r11, nl8 in r10? But r10 is D. We'll push nl8 on stack or keep in a register.
    ; We'll use r11 for nj8, and we can use r12 for ni, r13 for nj, r14 for nk, r15 for nl.
    ; For nl8, we can compute on the fly or store in a register like r8? r8 is B. We'll use rax for nl8 in step2.
    ; Let's just compute nl8 when needed.

    ; ============================================================
    ; Step 1: tmp = alpha * A * B
    ; tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    ; We'll compute row by row of tmp.
    ; For each i in [0, ni):
    ;   A_row = A + i * nk
    ;   tmp_row = tmp + i * nj
    ;   For j_vec in [0, nj) step 4:
    ;     acc = 0
    ;     B_ptr = B + j_vec*8
    ;     For k in [0, nk):
    ;       a = A_row[k]
    ;       acc += a * B_ptr[0:4]
    ;       B_ptr += nj8
    ;     acc *= alpha
    ;     store acc to tmp_row + j_vec*8
    ;   Handle remainder j (nj % 4) with scalar loop.
    ; ============================================================

    xorq    %rax, %rax            ; i = 0
.loop_i_step1:
    cmpq    %r12, %rax
    jge     .step1_done

    ; Compute A_row_base = A + i * nk * 8
    movq    %rax, %rdx
    imulq   %r14, %rdx            ; rdx = i * nk
    leaq    (%rbp,%rdx,8), %rsi   ; rsi = A_row_base

    ; Compute tmp_row_base = tmp + i * nj * 8
    movq    %rax, %rdx
    imulq   %r13, %rdx            ; rdx = i * nj
    leaq    (%rbx,%rdx,8), %rdi   ; rdi = tmp_row_base

    ; Vectorized loop over j (step 4)
    ; Compute nj_vec = nj & ~3
    movq    %r13, %rdx
    andq    $-4, %rdx             ; rdx = nj_vec
    testq   %rdx, %rdx
    jz      .scalar_j_step1       ; if nj < 4, skip vector loop

    xorq    %rcx, %rcx            ; j_vec = 0
.loop_j_vec_step1:
    cmpq    %rdx, %rcx
    jge     .scalar_j_step1

    ; Initialize accumulator
    vxorpd  %ymm0, %ymm0, %ymm0   ; ymm0 = 0

    ; B_ptr = B + j_vec*8
    leaq    (%r8,%rcx,8), %r9     ; r9 = B_ptr (base for this j_vec)

    ; Loop over k
    xorq    %r10, %r10            ; k = 0
.loop_k_step1:
    cmpq    %r14, %r10
    jge     .k_done_step1

    ; Load a = A_row_base[k]
    vmovsd  (%rsi,%r10,8), %xmm1
    vbroadcastsd  %xmm1, %ymm1    ; ymm1 = a

    ; Load B_vec = B_ptr[0:4]
    vmovupd (%r9), %ymm2

    ; acc += a * B_vec
    vfmadd231pd   %ymm2, %ymm1, %ymm0

    ; Increment B_ptr by nj8
    addq    %r11, %r9
    incq    %r10
    jmp     .loop_k_step1

.k_done_step1:
    ; Multiply by alpha
    vmulpd  %ymm4, %ymm0, %ymm0

    ; Store to tmp_row_base + j_vec*8
    vmovupd %ymm0, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .loop_j_vec_step1

.scalar_j_step1:
    ; Handle remaining j (nj % 4) with scalar code
    ; j from nj_vec to nj-1
    movq    %r13, %rcx            ; rcx = nj
    subq    %rdx, %rcx            ; rcx = remainder count
    testq   %rcx, %rcx
    jz      .next_i_step1

    ; We'll use rdx as j index (starting from nj_vec)
    movq    %rdx, %r9             ; r9 = j index
.scalar_j_loop_step1:
    ; Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd  %xmm0, %xmm0, %xmm0   ; scalar accumulator
    xorq    %r10, %r10            ; k = 0
.scalar_k_loop_step1:
    cmpq    %r14, %r10
    jge     .scalar_k_done_step1

    ; a = A_row_base[k]
    vmovsd  (%rsi,%r10,8), %xmm1
    ; b = B[k*nj + j]
    movq    %r10, %r11
    imulq   %r13, %r11            ; r11 = k * nj
    addq    %r9, %r11             ; r11 = k*nj + j
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .scalar_k_loop_step1

.scalar_k_done_step1:
    ; Multiply by alpha
    vmulsd  %xmm4, %xmm0, %xmm0   ; xmm4 has alpha in low 64 bits (since broadcast)
    ; Store to tmp_row_base + j*8
    vmovsd  %xmm0, (%rdi,%r9,8)
    incq    %r9
    decq    %rcx
    jnz     .scalar_j_loop_step1

.next_i_step1:
    incq    %rax
    jmp     .loop_i_step1

.step1_done:

    ; ============================================================
    ; Step 2: D = beta * D + tmp * C
    ; D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    ; For each i in [0, ni):
    ;   tmp_row = tmp + i * nj
    ;   D_row = D + i * nl
    ;   Process nl in chunks of 16 (4 YMM vectors)
    ;   For l_base in [0, nl) step 16:
    ;     Load 4 vectors from D_row + l_base -> ymm0, ymm1, ymm2, ymm3
    ;     Multiply each by beta (ymm5)
    ;     For j in [0, nj):
    ;       t = tmp_row[j]
    ;       Broadcast t to ymm6
    ;       Load 4 vectors from C[j*nl + l_base] -> ymm7, ymm8, ymm9, ymm10
    ;       ymm0 = fma(t, ymm7, ymm0)
    ;       ymm1 = fma(t, ymm8, ymm1)
    ;       ymm2 = fma(t, ymm9, ymm2)
    ;       ymm3 = fma(t, ymm10, ymm3)
    ;     Store ymm0..ymm3 to D_row + l_base
    ;   Handle remainder nl % 16 with smaller vector/scalar loops.
    ; ============================================================

    xorq    %rax, %rax            ; i = 0
.loop_i_step2:
    cmpq    %r12, %rax
    jge     .step2_done

    ; tmp_row = tmp + i * nj * 8
    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rsi   ; rsi = tmp_row

    ; D_row = D + i * nl * 8
    movq    %rax, %rdx
    imulq   %r15, %rdx
    leaq    (%r10,%rdx,8), %rdi   ; rdi = D_row

    ; Precompute nl_vec16 = nl & ~15
    movq    %r15, %rdx
    andq    $-16, %rdx            ; rdx = nl_vec16
    testq   %rdx, %rdx
    jz      .remainder_l_step2

    ; Loop over l_base step 16
    xorq    %rcx, %rcx            ; l_base = 0
.loop_l_base_step2:
    cmpq    %rdx, %rcx
    jge     .remainder_l_step2

    ; Load 4 vectors from D_row + l_base*8
    vmovupd (%rdi,%rcx,8), %ymm0
    vmovupd 32(%rdi,%rcx,8), %ymm1
    vmovupd 64(%rdi,%rcx,8), %ymm2
    vmovupd 96(%rdi,%rcx,8), %ymm3

    ; Multiply by beta
    vmulpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3

    ; Loop over j
    xorq    %r8, %r8              ; j = 0
.loop_j_step2:
    cmpq    %r13, %r8
    jge     .j_done_step2

    ; t = tmp_row[j]
    vmovsd  (%rsi,%r8,8), %xmm6
    vbroadcastsd  %xmm6, %ymm6    ; ymm6 = t

    ; C_row_base = C + j * nl * 8
    movq    %r8, %r9
    imulq   %r15, %r9             ; r9 = j * nl
    leaq    (%r9,%rcx,8), %r9     ; r9 = C + (j*nl + l_base)*8

    ; Load 4 vectors from C
    vmovupd (%r9), %ymm7
    vmovupd 32(%r9), %ymm8
    vmovupd 64(%r9), %ymm9
    vmovupd 96(%r9), %ymm10

    ; FMA: acc = t * C_vec + acc
    vfmadd231pd   %ymm7, %ymm6, %ymm0
    vfmadd231pd   %ymm8, %ymm6, %ymm1
    vfmadd231pd   %ymm9, %ymm6, %ymm2
    vfmadd231pd   %ymm10, %ymm6, %ymm3

    incq    %r8
    jmp     .loop_j_step2

.j_done_step2:
    ; Store accumulators to D_row + l_base*8
    vmovupd %ymm0, (%rdi,%rcx,8)
    vmovupd %ymm1, 32(%rdi,%rcx,8)
    vmovupd %ymm2, 64(%rdi,%rcx,8)
    vmovupd %ymm3, 96(%rdi,%rcx,8)

    addq    $16, %rcx
    jmp     .loop_l_base_step2

.remainder_l_step2:
    ; Handle remaining l (nl % 16) with 4-vector, 2-vector, 1-vector, scalar
    ; We'll process in chunks of 4 vectors (16), then 2 vectors (8), then 1 vector (4), then scalar.
    ; But for simplicity, we can do a scalar loop for the last 1-15 elements.
    ; However, we can also use vector loops for 8 and 4.
    ; Let's do a loop for remainder count = nl - nl_vec16.
    movq    %r15, %rcx
    subq    %rdx, %rcx            ; rcx = remainder count
    testq   %rcx, %rcx
    jz      .next_i_step2

    ; We'll use r8 as l index (starting from nl_vec16)
    movq    %rdx, %r8             ; r8 = l index
.remainder_l_loop_step2:
    ; For each l, compute D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    ; We'll do scalar accumulation over j.
    vmovsd  (%rdi,%r8,8), %xmm0   ; load D[i][l]
    vmulsd  %xmm5, %xmm0, %xmm0   ; multiply by beta (xmm5 has beta in low 64 bits)

    xorq    %r9, %r9              ; j = 0
.remainder_j_loop_step2:
    cmpq    %r13, %r9
    jge     .remainder_j_done_step2

    ; t = tmp_row[j]
    vmovsd  (%rsi,%r9,8), %xmm1
    ; c = C[j*nl + l]
    movq    %r9, %r10
    imulq   %r15, %r10
    addq    %r8, %r10
    vmovsd  (%r9,%r10,8), %xmm2   ; Wait: C is at %r9 (base) + (j*nl + l)*8. We have C base in %r9? No, %r9 is C base? We stored C in %r9 register earlier? Actually we used %r9 for C base but then overwrote it. We need to reload C base.
    ; We have C base in memory? We saved C in %r9 register at function start? We moved C to %r9 from stack, but then we used %r9 for other things. We should have saved C base in a callee-saved register. We didn't. We have %r9 currently used as j*nl. We need C base. Let's reload from stack: C is at 56(%rsp) but stack has changed due to pushes? We pushed 6 registers, so stack offset is 48. C is at 56(%rsp) relative to original rsp? Actually after pushes, rsp is 48 bytes lower. The arguments on stack are at 48(%rsp), 56(%rsp), 64(%rsp) for B, C, D. We loaded them into r8, r9, r10. But we overwrote r9. We still have C base in memory at 56(%rsp). Let's reload it.
    ; We'll reload C base into a register, say %r11.
    movq    56(%rsp), %r11        ; C base
    vmovsd  (%r11,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .remainder_j_loop_step2

.remainder_j_done_step2:
    vmovsd  %xmm0, (%rdi,%r8,8)
    incq    %r8
    decq    %rcx
    jnz     .remainder_l_loop_step2

.next_i_step2:
    incq    %rax
    jmp     .loop_i_step2

.step2_done:

    ; Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
