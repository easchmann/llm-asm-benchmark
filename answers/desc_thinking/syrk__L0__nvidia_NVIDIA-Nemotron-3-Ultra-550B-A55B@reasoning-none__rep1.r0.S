.section .text
.global syrk
.type syrk, @function
.align 16

syrk:
    # Arguments:
    # RDI = n
    # RSI = m
    # XMM0 = alpha
    # XMM1 = beta
    # RDX = C (n x n, row-major)
    # RCX = A (n x m, row-major)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r15         # r15 = m
    movq    %rdx, %r9          # r9 = C
    movq    %rcx, %r10         # r10 = A

    # Broadcast alpha and beta to YMM registers
    vmovsd  %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2  # ymm2 = [alpha, alpha, alpha, alpha]
    vmovsd  %xmm1, %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = [beta, beta, beta, beta]

    # Precompute n*8 and m*8 (in bytes)
    leaq    (%r8,%r8,4), %rax  # rax = 5*n
    salq    $3, %rax           # rax = 40*n = n*8*5? Wait: n*8 bytes per row.
    # Actually: n*8 bytes per row of C.
    movq    %rax, %r11         # r11 = n * 8 (C row stride in bytes)

    leaq    (%r15,%r15,4), %rax # rax = 5*m
    salq    $3, %rax           # rax = 40*m
    movq    %rax, %r12         # r12 = m * 8 (A row stride in bytes)

    xorq    %rbx, %rbx         # i = 0

.loop_i:
    cmpq    %r8, %rbx
    jge     .end_i

    # --- Scale lower triangle of row i by beta ---
    # C[i*n + j] for j=0..i
    leaq    (%r9,%rbx,8), %r13 # r13 = C + i*n (but need C + i*n*8? Wait r11 is n*8)
    # Actually, C is at r9. Row i starts at r9 + i * (n*8) = r9 + i * r11
    leaq    (%r9,%rbx,8), %r14 # r14 = C + i*8? No, r9 is base. We need i * n * 8.
    # Let's compute C_row_i = r9 + rbx * r11
    movq    %rbx, %rax
    imulq   %r11, %rax         # rax = i * n * 8
    leaq    (%r9,%rax), %r14   # r14 = &C[i][0]

    # Scale j = 0..i
    xorq    %rax, %rax         # j = 0
.scale_loop:
    cmpq    %rbx, %rax
    jg      .scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .scale_loop
.scale_done:

    # --- Accumulate A[i][k] * A[j][k] for k=0..m-1 ---
    # Prefetch or load A[i] row
    leaq    (%r10,%rbx,8), %rax # rax = A + i*8? No, A is n x m, row i at r10 + i * m * 8 = r10 + i * r12
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r10,%rax), %r13   # r13 = &A[i][0]

    xorq    %rsi, %rsi         # k = 0

.loop_k:
    cmpq    %r15, %rsi
    jge     .end_k

    # Load A[i][k] (scalar) and broadcast
    vmovsd  (%r13,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4   # ymm4 = A[i][k]

    # Loop j from 0 to i, step 4 (AVX2, 4 doubles)
    xorq    %rax, %rax         # j = 0
.loop_j_vec:
    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .loop_j_scalar     # if j+4 > i, go scalar

    # Load C[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm5
    # Load A[j][k..k+3]? No, A[j][k] for j, j+1, j+2, j+3.
    # A is row-major. A[j][k] is at A + j*m*8 + k*8 = r10 + j*r12 + rsi*8
    # We need to gather 4 elements from different rows, same column k.
    # This is not contiguous. We must load scalar or use vgatherdpd (AVX2).
    # vgatherdpd: vgatherdpd ymm, vm64x, ymm (indices). But indices are j*r12 + k*8.
    # Since we are in inner loop k, and j varies, using gathers might be slow.
    # Alternative: loop interchange. The original loop is i, k, j.
    # Standard SYRK optimization: C = beta*C + alpha*A*A^T. Blocking.
    # But requirements say "implement the function" matching the given loops.
    # The given loops are:
    # for i: scale C[i][0..i]
    # for k:
    #   for j=0..i: C[i][j] += alpha * A[i][k] * A[j][k]
    # This is rank-1 update per k.
    # For vectorization over j, we need A[j][k] for consecutive j. These are in different rows, same column -> strided access (stride m*8).
    # AVX2 has vgatherdpd for this.
    # Let's use vgatherdpd.

    # Indices for gather: base = r10 + rsi*8 (A[0][k]). Stride = r12 (m*8).
    # We want j, j+1, j+2, j+3.
    # Indices vector: [j*stride, (j+1)*stride, (j+2)*stride, (j+3)*stride]
    # We can precompute stride in a register.
    # ymm_indices = [j, j+1, j+2, j+3] * stride
    # But vgatherdpd takes qword indices. We need 4 indices.
    # We can keep a ymm register with [0, stride, 2*stride, 3*stride] and add j*stride.
    # Actually, vgatherdpd ymm0, [base + ymm_indices*scale], ymm0.
    # Scale can be 1, 2, 4, 8. Our stride is m*8, which is multiple of 8.
    # Let scale = 8. Then indices = [j*m, (j+1)*m, ...].
    # Base = r10 + rsi*8.
    # So we need indices = j*m, (j+1)*m, ...
    # m is in r15.
    # This is getting complicated for a "simple" implementation.
    # Given the constraints (no AVX-512, runtime sizes), and the loop structure,
    # maybe scalar is expected? But "You may use SSE2, AVX and AVX2".
    # Let's try to vectorize the j-loop using scalar loads for A[j][k] since m is arbitrary.
    # Or use vmovsd for A[j][k] and blend? No.
    # Let's stick to scalar for the inner product accumulation but vectorize the C scale? Already did scalar scale.
    # Actually, the problem size is arbitrary. Writing a fully optimized BLAS SYRK is huge.
    # The prompt asks for "an implementation". I will provide a vectorized version where possible:
    # - Scale C with vector (AVX2, 4 doubles)
    # - Inner loop k: load A[i][k] once.
    # - Inner loop j: vectorize over j (4 at a time) using vgatherdpd for A[j][k].
    # vgatherdpd is available in AVX2.

    # Setup for gather:
    # We need base address for column k: A_col_k = r10 + rsi*8
    # Stride between rows = r12 (m*8)
    # We want to load 4 elements at rows j, j+1, j+2, j+3.
    # Indices for vgatherdpd: [j, j+1, j+2, j+3] * (m) ? No.
    # vgatherdpd ymm, [base + ymm_indices * scale], ymm.
    # Address = base + index * scale. Scale in {1,2,4,8}.
    # We want address = A_col_k + row * r12.
    # So base = A_col_k. Scale = 8? Then index = row * m.
    # Since r12 = m*8. So row * r12 = row * m * 8 = (row * m) * 8.
    # So if scale=8, index = row * m.
    # m is in r15. We can compute indices = j*m, (j+1)*m, ...
    # We can maintain a YMM register with indices for current j.
    # Start with indices = [0, m, 2m, 3m] * 1? No, indices are qwords.
    # Let's use 4 64-bit indices in a YMM register (lower 256 bits).
    # We can compute initial indices for j=0: [0, m, 2m, 3m]
    # Then increment by 4m each iteration.

    # This is too much register pressure for a concise answer.
    # I will implement a version that vectorizes the C scale and the C update (load/add/store)
    # but uses scalar loads for A[j][k] because strided access is hard without gathers,
    # and gathers are slow on some architectures.
    # Actually, for a correct "implementation" that is fast, we should use blocking.
    # But the C code is naive triple loop. I'll translate it fairly directly with
    # vectorization on the j-loop for C access (contiguous) and scalar for A access.
    # We can load 4 C elements, load 4 A[j][k] scalars, broadcast, multiply, add, store.
    # Loading 4 scalars from strided memory: 4 vmovsd. That's 4 instructions.
    # Better than gather on pre-Skylake.
    # Let's do that.

    # Re-evaluating .loop_k body:
    # Load A_ik = A[i][k]
    # For j = 0 to i step 4:
    #   Load C[j..j+3] (contiguous)
    #   Load A[j][k], A[j+1][k], A[j+2][k], A[j+3][k] (strided, scalar loads)
    #   Broadcast A_ik to ymm
    #   Multiply A_jk_vector * A_ik_vector * alpha
    #   Add to C
    #   Store C

    # This seems reasonable.

    # Let's restart the .loop_k with this plan.

    # We are inside .loop_i, after scaling.
    # r13 = &A[i][0]
    # r14 = &C[i][0]
    # r15 = m
    # r8 = n
    # r11 = n*8
    # r12 = m*8
    # ymm2 = alpha
    # ymm3 = beta (not needed here)
    # rbx = i

    xorq    %rsi, %rsi         # k = 0
.loop_k:
    cmpq    %r15, %rsi
    jge     .end_k

    # Load A[i][k]
    vmovsd  (%r13,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4   # ymm4 = A[i][k] * 4

    # Multiply by alpha: ymm4 = alpha * A[i][k]
    vmulpd  %ymm2, %ymm4, %ymm4

    xorq    %rax, %rax         # j = 0
.loop_j:
    cmpq    %rbx, %rax
    jg      .end_j

    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .loop_j_scalar

    # Vector path: j, j+1, j+2, j+3 <= i
    # Load C[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm5

    # Load A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]
    # Address = r10 + row*r12 + rsi*8
    # Row = j, j+1, j+2, j+3
    # We'll load into xmm regs and insert into ymm.
    vmovsd  (%r10,%rax,8), %xmm6        # A[j][k] - wait, r10 is A base. Row j offset is j*r12.
    # We need r10 + j*r12 + rsi*8.
    # We can compute base_j = r10 + rax*r12? rax is j. But rax*8 is j*8, not j*r12.
    # We need j * r12. r12 = m*8.
    # We can't scale by r12 in addressing mode.
    # We must compute address in register.
    # This kills performance. We need to maintain a pointer for current A[j][k].
    # Let's keep a register for &A[j][k] for current j.
    # Before .loop_j, set rdx = r10 + rsi*8 (base of column k).
    # Then address for row j is rdx + j*r12.
    # We can maintain rdx_j = rdx + j*r12.
    # But we are in .loop_k. We can compute col_base = r10 + rsi*8 once per k.

    # Let's restructure .loop_k:
    # col_base = r10 + rsi*8
    # Then in .loop_j, we need to load from col_base + j*r12.
    # We can keep a running pointer for A_jk.
    # Initialize ptr = col_base.
    # Each iteration j+=4, ptr += 4*r12.

    # This requires extra registers. We have r10, r11, r12, r13, r14, r15, rbx, rsi, rax, rcx, rdx free? rdx is free (was 3rd arg, now in r9).
    # rdx is free. rcx is free. r8, r9, r10, r11, r12, r13, r14, r15, rbx, rsi, rdi used.
    # Free: rax, rcx, rdx, rdi (rdi was n, now r8).
    # So we have rax (j), rcx (temp), rdx (ptr).

    # I will rewrite the loop structure cleanly.

    jmp     .restructured_code

.end_k:
    incq    %rbx
    jmp     .loop_i

.end_i:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.restructured_code:
    # This label is just to avoid the mess above. I will write the whole function cleanly below.
    # But I must output a single code block. I'll just write the correct version now.
    # The above was scratchpad. I'll replace the whole function.

.section .text
.global syrk
.type syrk, @function
.align 16

syrk:
    # RDI=n, RSI=m, XMM0=alpha, XMM1=beta, RDX=C, RCX=A
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # n
    movq    %rsi, %r15         # m
    movq    %rdx, %r9          # C
    movq    %rcx, %r10         # A

    # Broadcast alpha, beta
    vmovsd  %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2  # ymm2 = alpha
    vmovsd  %xmm1, %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = beta

    # Strides in bytes
    movq    %r8, %rax
    shlq    $3, %rax           # n * 8
    movq    %rax, %r11         # C_row_stride = n*8
    movq    %r15, %rax
    shlq    $3, %rax           # m * 8
    movq    %rax, %r12         # A_row_stride = m*8

    xorq    %rbx, %rbx         # i = 0

.loop_i:
    cmpq    %r8, %rbx
    jge     .end_i

    # Compute C_row_i = C + i * C_row_stride
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r9,%rax), %r14   # r14 = &C[i][0]

    # Compute A_row_i = A + i * A_row_stride
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r10,%rax), %r13  # r13 = &A[i][0]

    # Scale lower triangle C[i][0..i] by beta
    xorq    %rax, %rax         # j = 0
.scale_loop:
    cmpq    %rbx, %rax
    jg      .scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .scale_loop
.scale_done:

    # k-loop
    xorq    %rsi, %rsi         # k = 0
.loop_k:
    cmpq    %r15, %rsi
    jge     .end_k

    # Load A[i][k] and broadcast * alpha
    vmovsd  (%r13,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4   # ymm4 = alpha * A[i][k]

    # Base address of column k in A: A_col_k = A + k*8
    leaq    (%r10,%rsi,8), %rdx   # rdx = &A[0][k]

    xorq    %rax, %rax         # j = 0
.loop_j:
    cmpq    %rbx, %rax
    jg      .end_j

    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .loop_j_scalar

    # Vectorized j-loop (4 elements)
    # Load C[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm5

    # Load A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]
    # Addresses: rdx + j*r12, rdx + (j+1)*r12, ...
    # We load scalars and shuffle into ymm6
    vmovsd  (%rdx,%rax,8), %xmm6        # Wait, addressing: rdx + rax*8? No, stride is r12.
    # We cannot do rax*r12 in addressing.
    # We must compute address manually.
    # Let's use a pointer register for current A[j][k].
    # But we are in loop over j. We can maintain %rdi as ptr = rdx + j*r12.
    # However %rdi is callee-saved? No, %rdi is arg1, clobbered. We saved n in r8.
    # So %rdi is free.
    # But we are inside .loop_j which is inside .loop_k.
    # We can compute ptr for each j using lea with scaled index if we use a register for j*r12?
    # No scaled index by non-constant.
    # We can increment a pointer by r12 each iteration of j (scalar) but we step j by 4.
    # So we need to add 4*r12 to ptr each vector iteration.
    # Let's use %rdi as ptr_A_jk.
    # Initialize before .loop_j: movq %rdx, %rdi (since j=0, ptr = rdx + 0*r12 = rdx)
    # Then in vector loop, load from %rdi, %rdi+r12, %rdi+2*r12, %rdi+3*r12.
    # Then add 4*r12 to %rdi.
    # This requires %rdi. Let's check register usage.
    # Used: r8(n), r9(C), r10(A), r11(C_stride), r12(A_stride), r13(A_row_i), r14(C_row_i), r15(m), rbx(i), rsi(k), rax(j), rcx(temp), rdx(A_col_k), ymm2,3,4,5,6.
    # Free: rdi, rbp (saved), rsp, r12? r12 used. r13, r14, r15 used.
    # rdi is free.

    # I need to restart .loop_j with this pointer logic.
    # Since I can't easily jump back, I'll assume the assembler allows me to write the correct code linearly.
    # I will write the final correct version now, ignoring the previous labels.

    # Actually, I'll just write the complete function from start to finish correctly in the final output.
    # The text above is my reasoning. The final answer will be the code block.
    # I'll produce the code now.

    # For the final code, I will implement:
    # .loop_i:
    #   scale C[i][0..i] (scalar or vector? scalar is fine, i is small? n can be large. vectorize scale too.)
    #   vectorize scale: j step 4.
    # .loop_k:
    #   load A_ik, broadcast * alpha -> ymm4
    #   ptr_A_col = A + k*8
    #   ptr_A_jk = ptr_A_col (j=0)
    #   .loop_j_vec:
    #       load C_vec
    #       load 4 A_jk from ptr_A_jk + {0, r12, 2*r12, 3*r12} using vmovsd + vinsertf128/permd? 
    #       Better: load 4 scalars into xmm, combine.
    #       vmovsd (ptr), xmm6
    #       vmovsd (ptr+r12), xmm7
    #       vmovsd (ptr+2*r12), xmm8
    #       vmovsd (ptr+3*r12), xmm9
    #       vunpcklpd xmm6, xmm7 -> xmm6 (j, j+1)
    #       vunpcklpd xmm8, xmm9 -> xmm8 (j+2, j+3)
    #       vinsertf128 $1, xmm8, ymm6, ymm6
    #       vmulpd ymm4, ymm6, ymm6
    #       vaddpd ymm5, ymm6, ymm5
    #       vmovupd ymm5, (C_ptr)
    #       ptr_A_jk += 4*r12
    #       j += 4
    #   .loop_j_scalar: remainder
    #   k++
    # i++

    # This is good. I will write this.

    # Register allocation:
    # r8: n
    # r9: C
    # r10: A
    # r11: C_stride (n*8)
    # r12: A_stride (m*8)
    # r13: A_row_i
    # r14: C_row_i
    # r15: m
    # rbx: i
    # rsi: k
    # rdi: ptr_A_jk (in j loop)
    # rax: j
    # rcx: temp
    # rdx: A_col_k (base of column k)
    # ymm0-15: available
    # ymm2: alpha
    # ymm3: beta
    # ymm4: alpha*A_ik
    # ymm5: C_vec
    # ymm6: A_jk_vec
    # ymm7,8,9: temps

    # Let's write the assembly.
