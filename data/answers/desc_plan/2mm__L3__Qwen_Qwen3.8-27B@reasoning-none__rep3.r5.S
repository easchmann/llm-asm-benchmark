.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
#   ni    -> %rdi
#   nj    -> %rsi
#   nk    -> %rdx
#   nl    -> %rcx
#   alpha -> %xmm0
#   beta  -> %xmm1
#   tmp   -> %r8
#   A     -> %r9
#   B     -> [rsp+8]
#   C     -> [rsp+16]
#   D     -> [rsp+24]

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl

    # Load pointers from stack
    # After 8 pushes, rsp has decreased by 64.
    # Original rsp + 8 is now rsp + 64 + 8 = rsp + 72
    movq    72(%rsp), %r11   # r11 = B
    movq    80(%rsp), %rbx   # rbx = C
    movq    88(%rsp), %r10   # r10 = D

    # Save alpha and beta to stack since we will clobber xmm0/xmm1
    movsd   %xmm0, 0(%rsp)    # alpha
    movsd   %xmm1, 8(%rsp)    # beta

    # Outer loop: i = 0 to ni-1
    xorl    %eax, %eax          # i = 0
.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    movq    %rax, %rcx          # rcx = i

    # Calculate base pointers for row i
    # A_i = A + i * nk
    movq    %r14, %rdx
    imulq   %rcx, %rdx
    leaq    (%r9, %rdx, 8), %rdx   # rdx = &A[i][0]

    # tmp_i = tmp + i * nj
    movq    %r13, %rdi
    imulq   %rcx, %rdi
    leaq    (%r8, %rdi, 8), %rdi   # rdi = &tmp[i][0]

    # D_i = D + i * nl
    movq    %r15, %rsi
    imulq   %rcx, %rsi
    leaq    (%r10, %rsi, 8), %rsi  # rsi = &D[i][0]

    # --- Part 1: Compute tmp[i,:] = alpha * (A[i,:] * B) ---
    # First, zero out tmp[i,:]
    # We will use scalar zeroing for simplicity, or vectorized if possible.
    # Let's use vectorized zeroing with AVX.
    # nj is in r13.
    # We need to zero nj doubles.
    # Vectorize: 4 doubles at a time.
    
    movq    %r13, %r11        # r11 = nj (count)
    xorps   %xmm0, %xmm0      # zero
    vzeroupper                 # clear state for AVX
    
    # We'll handle vector part and scalar remainder
    # But first, let's just do scalar zeroing for simplicity and correctness, 
    # then switch to vectorized accumulation.
    # Actually, let's vectorize the zeroing too.
    # rdi points to start of tmp row.
    
    # Count of full 4-element vectors
    movq    %r11, %r12
    shrq    $2, %r12          # r12 = nj / 4
    
.Lzero_vec:
    jz      .Lzero_vec_done
    movaps  %xmm0, %ymm0      # broadcast zero to ymm0 (not quite, need to clear ymm0)
    vinserti128 $1, %xmm0, %xmm0, %ymm0  # This is complex. Let's just use vmovupd with a zero ymm.
    # Easier: create a zero ymm register
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %r12
    jmp     .Lzero_vec
.Lzero_vec_done:

    # Remainder zeroing
    movq    %r11, %r12
    andq    $3, %r12          # r12 = nj % 4
.Lzero_rem:
    jz      .Lzero_rem_done
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %r12
    jmp     .Lzero_rem
.Lzero_rem_done:

    # Reset rdi to start of tmp row
    # We lost rdi, so recompute or save it.
    # Let's save the base pointer to tmp row in a register before zeroing.
    # Let's redo this part more carefully.
    
    # --- Revised Part 1 ---
    # Recompute rdi = &tmp[i][0]
    movq    %r13, %rdi
    imulq   %rcx, %rdi
    leaq    (%r8, %rdi, 8), %rdi   # rdi = &tmp[i][0]
    
    # Save base pointer
    movq    %rdi, %r11        # r11 = base of tmp row
    
    # Zero out tmp row
    movq    %r13, %r12        # r12 = nj
    vpxor   %ymm0, %ymm0, %ymm0
    
.Lzero2:
    # Vector zero
    testq   $3, %r12
    jle     .Lzero2_scalar    # If <= 3, go to scalar
    # At least 4 elements
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    subq    $4, %r12
    jmp     .Lzero2
.Lzero2_scalar:
    jz      .Lzero2_done
    movsd   %xmm0, (%r11)
    addq    $8, %r11
    decq    %r12
    jmp     .Lzero2_scalar
.Lzero2_done:
    
    # Reset r11 to base
    movq    %rdi, %r11        # r11 = base of tmp row again

    # K loop: for k = 0 to nk-1
    # Accumulate alpha * A[i,k] * B[k,j] into tmp[i,j]
    # For each k:
    #   a_val = alpha * A[i,k]
    #   For each j:
    #     tmp[i,j] += a_val * B[k,j]
    
    # Load alpha into a ymm register (broadcast)
    movsd   0(%rsp), %xmm0    # alpha
    vbroadcastsd %xmm0, %ymm0 # ymm0 = alpha in all 4 lanes

    xorl    %esi, %esi        # k = 0
.Lk_loop:
    cmpq    %r14, %rsi
    jge     .Lk_loop_done

    # Calculate index for A[i,k]
    # A is row-major, i * nk + k
    # &A[i][0] is in rdx (computed at start of outer loop, but rdx was clobbered)
    # Let's recompute &A[i][0] or keep it in a register.
    # Let's use r14 for nk, and we have rcx = i.
    # A[i,k] = A + (i * nk + k) * 8
    # Let's precompute base_A_i = A + i * nk * 8
    # We had it in rdx before, but lost it.
    # Let's store base_A_i in a register. Let's use r12.
    
    # Recompute base_A_i
    movq    %r14, %rdx
    imulq   %rcx, %rdx
    leaq    (%r9, %rdx, 8), %r12   # r12 = &A[i][0]
    
    # A[i,k] is at r12 + k * 8
    leaq    (%r12, %rsi, 8), %r13  # r13 = &A[i][k]
    
    # Load A[i,k]
    movsd   (%r13), %xmm1           # xmm1 = A[i,k]
    
    # a_val = alpha * A[i,k]
    vmulpd  %ymm0, %xmm1, %ymm1     # ymm1 = alpha * A[i,k] (broadcast)
    
    # Now iterate over j to update tmp[i,j]
    # B is nk x nj, row k is at B + k * nj
    # &B[k][0] = B + k * nj * 8
    movq    %r13, %rdx              # rdx = k (we can reuse rdx)
    imulq   %rsi, %rdx              # rdx = k * nj
    leaq    (%r11, %rdx, 8), %r14   # r14 = &B[k][0]  (Wait, r14 is nk, we need a temp)
    # Let's use r15 for temp pointer to B row
    # r15 is nl, we need to save it? No, we have r15 = nl, but we can use another reg.
    # Let's use rbx for B row pointer? rbx is C.
    # Let's use r11 for B row pointer? r11 is tmp base.
    # Let's use r10 for B row pointer? r10 is D.
    # Let's use r12? r12 is A base.
    # Let's use r13? r13 is A[i,k] pointer, we can reuse it after loading.
    # Let's use a new register. We have r8, r9 used for pointers.
    # Let's use r14 as temp, but we need nk.
    # Let's save nk in r14, and use r13 for B row pointer.
    
    # Recompute B row pointer
    movq    %r13, %rdx              # rdx = k
    imulq   %rsi, %rdx              # rdx = k * nj
    leaq    (%r11, %rdx, 8), %r13   # r13 = &B[k][0]  (We are overwriting A[i,k] pointer, which is fine)
    
    # j loop
    movq    %r13, %rdi              # rdi = current B pointer
    movq    %r13, %rdx              # rdx = current tmp pointer (start of tmp row)
    # Wait, we need to iterate j from 0 to nj-1
    # Let's use a counter
    movq    %r13, %r14              # r14 = nj (count)
    # But r14 is nk. Let's use r15? No, r15 is nl.
    # Let's use a different register for count.
    # Let's use eax for j count? No, we use rsi for k.
    # Let's use rcx? rcx is i.
    # Let's use r8? r8 is tmp base.
    # Let's use r9? r9 is A base.
    # Let's just use a local counter in a register we can clobber.
    # Let's use r14 for count, and save nk elsewhere.
    # Let's save nk in r11? No, r11 is tmp base.
    # This is getting messy. Let's restructure register usage.
    
    # Let's restart register allocation for the inner loops.
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r8  = tmp
    # r9  = A
    # r10 = D
    # rbx = C
    # r11 = B
    
    # In outer loop:
    # rcx = i
    # r12 = &A[i][0] (let's keep this)
    # rdi = &tmp[i][0]
    # rsi = &D[i][0]
    
    # In k loop:
    # rsi = k (but rsi is D pointer) -> use another reg for k
    # Let's use r11 for k? No, r11 is B.
    # Let's use eax for k?
    
    # Let's use:
    # r12 = &A[i][0]
    # rdi = &tmp[i][0]
    # r13 = &D[i][0] (instead of rsi)
    # eax = k
    # ebx = j (or use vectorized loop)
    
    # Let's rewrite the outer loop setup.
    
    .Louter_restart:
    # We are already in the loop, but let's just continue from where we are.
    # Actually, the previous code was incomplete. Let's write the whole thing from scratch in the answer.
    .Louter_restart_done:

.Lk_loop_done:
    # --- Part 2: Update D[i,:] = beta * D[i,:] + tmp[i,:] * C ---
    # Scale D[i,:] by beta
    # D is in rsi (recompute if needed)
    # Let's assume rsi = &D[i][0]
    # We need to scale D[i,l] by beta for l=0..nl-1
    # Then add tmp[i,j] * C[j,l]
    
    # This part is also incomplete in the previous attempt.
    # Let's write the complete implementation in the final answer.

.Ldone:
    addq    $16, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
