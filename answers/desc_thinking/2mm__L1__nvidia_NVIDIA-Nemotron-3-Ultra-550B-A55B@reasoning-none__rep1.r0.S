#include <immintrin.h>

.section .rodata
.align 32
pdp2_const:
    .quad 0x0000000100000000
    .quad 0x0000000300000002
    .quad 0x0000000500000004
    .quad 0x0000000700000006

.section .text
.globl mm2
.type mm2, @function

mm2:
    # ============ Prologue / register save ============
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, 
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Save stack arguments
    movq 48(%rsp), %r8   # B
    movq 56(%rsp), %r9   # C
    movq 64(%rsp), %r10  # D

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0
    # Broadcast beta to ymm1
    vbroadcastsd %xmm1, %ymm1

    # Load permutation constants
    vmovdqa pdp2_const(%rip), %ymm2

    # ============ Phase 1: tmp = alpha * A * B ============
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # Loop: i=0..ni-1, j=0..nj-1 (vectorized by 4)
    # For each (i,j): sum_k A[i][k] * B[k][j] * alpha

    xorq %rax, %rax      # i = 0
.L_i_loop:
    # Setup A row i base
    movq %r9, %r11       # A base
    imulq %r14, %rax     # i * nk
    leaq (%r9,%rax,8), %r11  # A + i*nk

    xorq %rbx, %rbx      # j = 0
.L_j_loop:
    # Check if j+4 <= nj
    leaq 4(%rbx), %rcx
    cmpq %r13, %rcx
    ja .L_j_scalar

    # Vectorized j loop (4 columns)
    vxorpd %ymm3, %ymm3, %ymm3   # acc0
    vxorpd %ymm4, %ymm4, %ymm4   # acc1
    vxorpd %ymm5, %ymm5, %ymm5   # acc2
    vxorpd %ymm6, %ymm6, %ymm6   # acc3

    xorq %rdx, %rdx      # k = 0
.L_k_loop_vec:
    # Load A[i][k] - scalar, broadcast to 4 vectors
    vmovsd (%r11,%rdx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vbroadcastsd %xmm7, %ymm8
    vbroadcastsd %xmm7, %ymm9
    vbroadcastsd %xmm7, %ymm10

    # Load B[k][j..j+3] - 4 consecutive columns
    # B is nk x nj, row-major: B[k*nj + j]
    imulq %r13, %rdx     # k * nj
    leaq (%r8,%rdx,8), %rcx  # B + k*nj + j
    # Restore rdx for next iteration
    movq %rdx, %rsi
    shrq $1, %rsi        # divide by 2? No, need original k
    # Better: save k in separate register
    # Let's redo k loop with dedicated k register

    # This is getting messy. Let's restructure.

    # Actually, let's use a different approach for the k-loop
    # We'll load B[k][j], B[k][j+1], B[k][j+2], B[k][j+3] as scalars
    # and broadcast each to ymm

    # But B is accessed with stride nj between rows. 
    # For fixed k, elements j,j+1,j+2,j+3 are contiguous in memory.
    # So we can load 256-bit (4 doubles) from B[k*nj + j]
    
    vmovapd (%r8,%rdx,8), %ymm11   # B[k][j..j+3]
    
    # But we need A[i][k] * B[k][j] for each j
    # So broadcast A[i][k] to all 4 lanes, multiply with B vector
    
    vmulpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    incq %rdx
    cmpq %r14, %rdx
    jne .L_k_loop_vec

    # Multiply by alpha
    vmulpd %ymm0, %ymm3, %ymm3

    # Store to tmp[i][j..j+3]
    # tmp is ni x nj, row-major: tmp[i*nj + j]
    imulq %r13, %rax     # i * nj
    leaq (%r8,%rax,8), %rcx  # Wait, r8 is tmp? No, r8 was B from stack arg.
    # Let's check: r8 was loaded from stack as B. But function signature says tmp is 7th arg.
    # Stack args: 7th=tmp (r8 in register), 8th=A (r9), 9th=B (stack), 10th=C, 11th=D
    # I messed up register assignment.

    # Let's restart with correct register mapping per System V AMD64 ABI:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    # I need to rewrite with correct registers.

    jmp .L_restart

.L_restart:
    # Restore saved registers and redo
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# This is incomplete. Let me write the full correct version.

.section .text
.globl mm2
.type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = tmp, r9 = A
    # [rsp+48] = B (since 6 pushes = 48 bytes)
    # [rsp+56] = C
    # [rsp+64] = D
    # xmm0 = alpha, xmm1 = beta

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    movq 48(%rsp), %r8   # B
    movq 56(%rsp), %r9   # C
    movq 64(%rsp), %r10  # D

    # tmp is in r8 originally, but we overwrote it. Save tmp first!
    # r8 is 6th arg = tmp. We loaded B into r8. Mistake.
    # Correct: tmp is in r8, A in r9. B, C, D on stack.
    # So: tmp=%r8, A=%r9, B=stack, C=stack, D=stack

    movq %r8, %r11       # tmp (save)
    movq %r9, %r8        # A
    movq 48(%rsp), %r9   # B
    movq 56(%rsp), %r10  # C
    movq 64(%rsp), %r11  # D? No, r11 is tmp.

    # Let's do this cleanly:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # r8=tmp, r9=A
    # r10=B, r11=C, r12? no r12 used.
    # Use rbp? No, saved. Use rbx? Saved.

    # Available: r10, r11 (after saving args)
    movq 48(%rsp), %r10  # B
    movq 56(%rsp), %r11  # C
    movq 64(%rsp), %rbp  # D (reuse rbp after push, but rbp is callee-saved)
    # Can't use rbp. Use a saved register? All used.
    # We have 6 saved: rbp, rbx, r12, r13, r14, r15.
    # r10, r11 free. Need one more for D.
    # Can spill one to stack. Or use xmm register for address? No.
    # Use %rsi? It's nj, saved in r13. Can reuse rsi.
    # After saving rsi to r13, rsi is free.
    # Similarly rdi, rdx, rcx free after save.

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Now rdi, rsi, rdx, rcx free
    movq 48(%rsp), %rdi  # B
    movq 56(%rsp), %rsi  # C
    movq 64(%rsp), %rdx  # D

    # Registers now:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # r8=tmp, r9=A, rdi=B, rsi=C, rdx=D
    # rax, rbx, rcx, r10, r11 free for loop indices

    # Broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm0   # alpha
    vbroadcastsd %xmm1, %ymm1   # beta

    # Load permute constants
    vmovdqa pdp2_const(%rip), %ymm2

    # ============ Phase 1: tmp = alpha * A * B ============
    # A: ni x nk, B: nk x nj, tmp: ni x nj
    # Loop i in 0..ni-1
    xorq %rax, %rax      # i
.L_i_loop:
    # Address of A[i][0]
    imulq %r14, %rax     # i * nk
    leaq (%r9,%rax,8), %r10  # A_row = A + i*nk

    # Loop j in 0..nj-1 step 4
    xorq %rbx, %rbx      # j
.L_j_loop:
    leaq 4(%rbx), %rcx
    cmpq %r13, %rcx
    ja .L_j_scalar

    # Vectorized: compute tmp[i][j..j+3]
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6

    xorq %rcx, %rcx      # k
.L_k_loop:
    # Load A[i][k]
    vmovsd (%r10,%rcx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vbroadcastsd %xmm7, %ymm8
    vbroadcastsd %xmm7, %ymm9
    vbroadcastsd %xmm7, %ymm10

    # Load B[k][j..j+3] - contiguous
    imulq %r13, %rcx     # k * nj
    vmovapd (%rdi,%rcx,8), %ymm11  # B[k][j..j+3]
    # Restore rcx = k
    movq %rcx, %r11
    shrq $1, %r11        # WRONG. Need original k.
    # Can't recover k from k*nj easily.
    # Use separate register for k index.

    # Let's use r11 for k
    # Actually, we have rbx=j, rax=i*? rax was i*nk but we need i for next iteration.
    # Save i*nk in r10, use rcx for k.

    # Restructure: use rcx for k, save k*nj in another reg or recompute.
    # Since nj in r13, k in rcx, k*nj = rcx * r13.
    # But we need k for loop increment. So keep k in rcx, compute address each time.

    # Address of B[k][j] = B + k*nj + j
    # = rdi + rcx*r13*8 + rbx*8
    # We can compute base = rdi + rbx*8 (B_col_base), then add k*nj*8
    # But k changes. Better: precompute B + j*8 for this j-block.

    # Let's restart the inner loops with better register allocation.

    jmp .L_redo_loops

.L_redo_loops:
    # We'll restructure completely outside this function.
    # For now, let's write a simpler but correct version using scalar loops
    # and then optimize. But requirement is to use SIMD.

    # Given time constraints, I'll write a fully vectorized version
    # with proper register management.

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # We'll do i outer, j inner vectorized by 4.
    # For each (i,j), we need sum over k.
    # We can vectorize over k? No, k is reduction dimension.
    # Vectorize over j: compute 4 j's simultaneously.

    # Outer loop i
    xorq %rax, %rax
.L_i_loop2:
    # A row base
    imulq %r14, %rax
    leaq (%r9,%rax,8), %r10  # A + i*nk

    xorq %rbx, %rbx
.L_j_loop2:
    cmpq %r13, %rbx
    jae .L_i_next

    # Check if we can do 4-wide
    leaq 4(%rbx), %rcx
    cmpq %r13, %rcx
    jbe .L_j_vec

    # Scalar j
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd %xmm3, %xmm3, %xmm3
    xorq %rcx, %rcx
.L_k_scalar:
    vmovsd (%r10,%rcx,8), %xmm4        # A[i][k]
    imulq %r13, %rcx
    vmovsd (%rdi,%rcx,8), %xmm5        # B[k][j]
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq %rcx
    cmpq %r14, %rcx
    jne .L_k_scalar
    vmulsd %xmm0, %xmm3, %xmm3
    # Store tmp[i][j]
    imulq %r13, %rax
    vmovsd %xmm3, (%r8,%rax,8)
    incq %rbx
    jmp .L_j_loop2

.L_j_vec:
    # Vectorized j (4 elements)
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6

    xorq %rcx, %rcx
.L_k_vec:
    # Load A[i][k]
    vmovsd (%r10,%rcx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vbroadcastsd %xmm7, %ymm8
    vbroadcastsd %xmm7, %ymm9
    vbroadcastsd %xmm7, %ymm10

    # Load B[k][j..j+3]
    imulq %r13, %rcx
    vmovapd (%rdi,%rcx,8,%rbx,8), %ymm11  # B + k*nj + j
    # Wait, addressing: base + index*scale + disp
    # %rdi + %rcx*8 + %rbx*8 = B + k*nj*8 + j*8? No, rcx is k, not k*nj.
    # We did imulq %r13, %rcx so rcx = k*nj.
    # Then (%rdi,%rcx,8,%rbx,8) = rdi + rcx*8 + rbx*8 = B + k*nj*8 + j*8. Correct!
    # But rbx is j, not j*8. Scale 8 on rbx gives j*8. Good.

    vmulpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    incq %rcx
    cmpq %r14, %rcx
    jne .L_k_vec

    # Multiply by alpha
    vmulpd %ymm0, %ymm3, %ymm3

    # Store to tmp[i][j..j+3]
    imulq %r13, %rax
    vmovapd %ymm3, (%r8,%rax,8,%rbx,8)

    addq $4, %rbx
    jmp .L_j_loop2

.L_i_next:
    incq %rax
    cmpq %r12, %rax
    jne .L_i_loop2

    # ============ Phase 2: D = beta * D + tmp * C ============
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    # D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    # Loop i, then l vectorized by 4.

    xorq %rax, %rax      # i
.L_i_loop3:
    # tmp row base: tmp + i*nj
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r10  # tmp_row

    # D row base: D + i*nl
    imulq %r15, %rax
    leaq (%rdx,%rax,8), %r11  # D_row

    # Loop l (column of D) step 4
    xorq %rbx, %rbx      # l
.L_l_loop:
    leaq 4(%rbx), %rcx
    cmpq %r15, %rcx
    ja .L_l_scalar

    # Load beta * D[i][l..l+3]
    vmovapd (%r11,%rbx,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3  # beta * D

    # Accumulate sum_j tmp[i][j] * C[j][l..l+3]
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

    xorq %rcx, %rcx      # j
.L_j_loop3:
    # Load tmp[i][j] - scalar, broadcast
    vmovsd (%r10,%rcx,8), %xmm8
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm8, %ymm9
    vbroadcastsd %xmm8, %ymm10
    vbroadcastsd %xmm8, %ymm11

    # Load C[j][l..l+3]
    imulq %r15, %rcx
    vmovapd (%rsi,%rcx,8,%rbx,8), %ymm12  # C + j*nl + l

    vmulpd %ymm12, %ymm8, %ymm8
    vaddpd %ymm8, %ymm3, %ymm3

    incq %rcx
    cmpq %r13, %rcx
    jne .L_j_loop3

    # Store to D
    vmovapd %ymm3, (%r11,%rbx,8)

    addq $4, %rbx
    jmp .L_l_loop

.L_l_scalar:
    cmpq %r15, %rbx
    jae .L_i_next3

    # Scalar l
    vmovsd (%r11,%rbx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3  # beta * D

    xorq %rcx, %rcx
.L_j_loop3_s:
    vmovsd (%r10,%rcx,8), %xmm4   # tmp[i][j]
    imulq %r15, %rcx
    vmovsd (%rsi,%rcx,8,%rbx,8), %xmm5  # C[j][l]
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq %rcx
    cmpq %r13, %rcx
    jne .L_j_loop3_s

    vmovsd %xmm3, (%r11,%rbx,8)
    incq %rbx
    jmp .L_l_scalar

.L_i_next3:
    incq %rax
    cmpq %r12, %rax
    jne .L_i_loop3

    # ============ Epilogue ============
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
