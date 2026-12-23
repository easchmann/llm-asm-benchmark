# trmm.s
# void trmm(long m, long n, double alpha, const double *A, double *B)
# x86-64 Linux, System V calling convention
# Uses SSE2, AVX, AVX2

.text
.globl trmm
.p2align 4

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp           # 32 bytes for ymm6, ymm7
    vmovapd %ymm6, 16(%rsp)
    vmovapd %ymm7, 32(%rsp)

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rcx = A
    # %r8  = B

    # Save arguments to callee-saved registers
    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = B

    # alpha is in %xmm0, broadcast to %ymm3
    vmovddup %ymm3, %xmm0     # ymm3 = [alpha, alpha, alpha, alpha]

    # Check for trivial cases
    cmpq    $0, %r14
    jle     .L_done
    cmpq    $0, %r15
    jle     .L_done

    # Precompute strides
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        # rbx = m * 8 (stride of A in bytes)
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = n * 8 (stride of B in bytes)

    # Outer loop over rows i = 0 to m-1
    xorq    %rcx, %rcx        # rcx = i

.L_i_loop:
    cmpq    %r14, %rcx
    jge     .L_done

    # Compute number of vector chunks (4 doubles each)
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8         # r8 = n / 4
    xorq    %r9, %r9          # r9 = j_chunk

.L_j_loop:
    cmpq    %r8, %r9
    jge     .L_rem

    # j_offset in bytes = r9 * 32
    movq    %r9, %rax
    shlq    $5, %rax
    movq    %rax, %r11        # r11 = j_byte_offset

    # Compute &B[i][j_offset]
    # B[i][j] = B + i*n*8 + j*8 = B + (i*n + j)*8
    # We have:
    # r10 = n*8
    # r9 = j_chunk, so j = r9*4
    # r11 = j*8 = r9*32
    # addr = B + i*r10 + r11
    leaq    (%r13, %rcx, %r10), %rax  # rax = B + i*n*8  (this is wrong, r10 is n*8, so %rcx, %r10 is i * (n*8)?? No, lea with scale is base + index*scale)
    # lea rax, [r13 + rcx * r10] is not valid syntax. r10 must be a scale factor (1,2,4,8).
    # We need to compute i * (n*8) + j*8.
    # Let's re-calculate.
    # r14 = m, r15 = n
    # stride_B = n * 8. Let's store stride_B in r10.
    # stride_A = m * 8. Let's store stride_A in rbx.
    
    # Re-doing address calculation for B[i][j_offset]
    # We want &B[i][j_offset] = r13 + i * stride_B + j_offset_bytes
    # i * stride_B = i * n * 8
    # We can't use imul with register multiplier easily without extra instructions if we want to keep it fast, but imul is fine.
    # However, we can precompute i * stride_B in the i-loop increment if we maintain a pointer.
    # But we reset pointers for each j_chunk? No, we can maintain a base pointer for row i.
    
    # Let's maintain a pointer to the start of row i in B: %r13 + i * stride_B
    # Let's call this %r11_base? No, %r11 is used for j_offset.
    # Let's use %rax for base calculation.
    
    movq    %rcx, %rax
    mulq    %r15              # rax = i * n (r15 is n)
    leaq    (%r13, %rax, 8), %rax  # rax = B + i*n*8
    addq    %r11, %rax        # rax = B + i*n*8 + j_offset_bytes
    vmovapd (%rax), %ymm0     # ymm0 = B[i][j_offset ... j_offset+3]
    movq    %rax, %rbp         # rbp = save &B[i][j_offset] for store (using rbp as temp, we pushed rbp so it's safe to clobber? No, rbp is frame pointer. We pushed it. We can use it as a general register if we are careful, or just use r11? r11 has j_offset. Let's use r8? r8 has n/4. Let's use r12? No r12 is A. Let's use a stack slot or just reuse a register we don't need.
    # Actually, we can just keep the address in rax until we need to store. But we need to compute other addresses.
    # Let's save the store address in %r15? No r15 is n.
    # Let's use %r12? No.
    # Let's just recompute or use a register we aren't using.
    # We are using: r14(m), r15(n), r12(A), r13(B), rbx(stride_A), r10(stride_B), rcx(i), r9(j_chunk), r8(n/4), r11(j_offset).
    # Free: rax, rdx, rsi, rdi (args gone), r9 (used), r8 (used).
    # We can use %rdi or %rsi or %rdx or %rax.
    # Let's use %rdi for the store address.
    movq    %rax, %rdi         # rdi = store address

    # Initialize k loop: k starts at i+1
    leaq    1(%rcx), %r9      # r9 = i + 1 (reusing r9 as k)
    cmpq    %r14, %r9
    jge     .L_store

    # Compute &A[k][i] for k = i+1
    # A[k][i] = A + k*m + i
    # addr = A + (k*m + i)*8
    # k = r9, m = r14, i = rcx
    movq    %r9, %rax
    mulq    %r14              # rax = k * m
    addq    %rcx, %rax        # rax = k * m + i
    leaq    (%r12, %rax, 8), %rax # rax = &A[k][i]
    # We need to step this by m*8 each time. rbx = m*8.

    # Compute &B[k][j_offset] for k = i+1
    # B[k][j] = B + k*n + j
    # addr = B + (k*n + j)*8
    # j = r11/8? No, r11 is j_offset in bytes. So j = r11/8.
    # Wait, r11 = j_chunk * 32. j = j_chunk * 4.
    # B[k][j_offset] = B + k*n*8 + j_offset
    # k = r9
    movq    %r9, %rdx
    mulq    %r15              # rdx = k * n
    leaq    (%r13, %rdx, 8), %rdx # rdx = B + k*n*8
    addq    %r11, %rdx        # rdx = B + k*n*8 + j_offset
    # We need to step this by n*8 each time. r10 = n*8.

.L_k_loop:
    vmovddup (%rax), %ymm2    # ymm2 = [A[k][i], A[k][i], A[k][i], A[k][i]]
    vmovapd  (%rdx), %ymm1    # ymm1 = B[k][j_offset ... j_offset+3]
    vmulpd   %ymm2, %ymm1, %ymm1 # ymm1 = A[k][i] * B[k][j_offset ...]
    vaddpd   %ymm1, %ymm0, %ymm0 # ymm0 += ymm1
    addq     %rbx, %rax       # A pointer += stride_A
    addq     %r10, %rdx       # B pointer += stride_B
    incq     %r9
    cmpq     %r14, %r9
    jl       .L_k_loop

.L_store:
    vmulpd   %ymm3, %ymm0, %ymm0 # ymm0 = alpha * ymm0
    vmovapd  %ymm0, (%rdi)       # Store back to B[i][j_offset]
    
    # Next j_chunk
    # We incremented r9 (which was k) in the k loop. We need to increment j_chunk.
    # Wait, in the k loop we modified r9. We need a separate register for j_chunk.
    # Let's restructure.
    # In .L_j_loop, r9 was j_chunk.
    # We used r9 as k. This overwrote j_chunk.
    # We need to save j_chunk or use a different register for k.
    # Let's use %rdx for k? But rdx is used for B pointer.
    # Let's use %rsi for k?
    
    # Let's restart the loop structure slightly to fix register usage.
    # r14 = m, r15 = n, r12 = A, r13 = B
    # rbx = m*8, r10 = n*8
    # rcx = i
    # r8 = n/4
    # r9 = j_chunk
    # r11 = j_offset_bytes
    # Free regs for k loop: rax (A ptr), rdx (B ptr), rsi (k counter), rdi (store ptr)
    
    # Back to .L_j_loop body:
    # We already computed store addr in rdi.
    # We need to re-init k pointers correctly if we restart.
    
    # Let's fix the code block below.

.L_j_loop_fixed:
    # (This label is just for clarity, we jump to .L_j_loop_check)
    pass

# Let's rewrite the main loop part cleanly.

    # ... (previous code up to .L_j_loop) ...
    # cmpq %r8, %r9
    # jge .L_rem

    # r9 = j_chunk
    # Calculate j_offset
    movq    %r9, %rax
    shlq    $5, %rax
    movq    %rax, %r11        # r11 = j_offset_bytes

    # Calculate store address &B[i][j_offset]
    movq    %rcx, %rax
    mulq    %r15
    leaq    (%r13, %rax, 8), %rax
    addq    %r11, %rax
    movq    %rax, %rdi        # rdi = store_addr
    vmovapd (%rax), %ymm0     # ymm0 = B[i][j_offset]

    # Init k loop
    leaq    1(%rcx), %rsi     # rsi = k = i+1
    cmpq    %r14, %rsi
    jge     .L_store_fixed

    # Init A ptr: &A[k][i]
    movq    %rsi, %rax
    mulq    %r14
    addq    %rcx, %rax
    leaq    (%r12, %rax, 8), %rax # rax = A_ptr

    # Init B ptr: &B[k][j_offset]
    movq    %rsi, %rdx
    mulq    %r15
    leaq    (%r13, %rdx, 8), %rdx # rdx = B_row_ptr_start
    addq    %r11, %rdx             # rdx = B_ptr

.L_k_loop_fixed:
    vmovddup (%rax), %ymm2
    vmovapd  (%rdx), %ymm1
    vmulpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    addq     %rbx, %rax       # A += m*8
    addq     %r10, %rdx       # B += n*8
    incq     %rsi
    cmpq     %r14, %rsi
    jl       .L_k_loop_fixed

.L_store_fixed:
    vmulpd   %ymm3, %ymm0, %ymm0
    vmovapd  %ymm0, (%rdi)
    incq     %r9              # j_chunk++
    jmp      .L_j_loop

.L_rem:
    # Handle remainder columns
    # j starts at (n/4) * 4
    movq    %r8, %rax
    shlq    $2, %rax
    movq    %rax, %r9           # r9 = j (column index)

.L_rem_loop:
    cmpq    %r15, %r9
    jge     .L_next_i

    # j_byte = r9 * 8
    movq    %r9, %rax
    shlq    $3, %rax
    # Compute &B[i][j]
    # B[i][j] = B + i*n*8 + j*8
    # We have i*n*8 from before? No, let's recompute.
    movq    %rcx, %rdx
    mulq    %r15
    leaq    (%r13, %rdx, 8), %rdx # rdx = B + i*n*8
    addq    %rax, %rdx             # rdx = &B[i][j]
    movsd   (%rdx), %xmm0          # xmm0 = B[i][j]
    movq    %rdx, %rbp             # Save store address (using rbp as temp, it's pushed)

    # Initialize k loop for remainder
    leaq    1(%rcx), %r11         # r11 = k (using r11 as temp, it held j_offset but we're in rem loop now)
    cmpq    %r14, %r11
    jge     .L_end_k_rem

.L_k_rem:
    # Compute &A[k][i]
    movq    %r11, %rax
    mulq    %r14
    addq    %rcx, %rax
    leaq    (%r12, %rax, 8), %rax # rax = &A[k][i]

    # Compute &B[k][j]
    movq    %r11, %rdx
    mulq    %r15
    leaq    (%r13, %rdx, 8), %rdx # rdx = B + k*n*8
    addq    %rax, %rdx             # Wait, rax is A address. We need j*8.
    # Let's re-calc B address.
    # B[k][j] = B + k*n*8 + j*8
    # We have rdx = B + k*n*8.
    # We need to add j*8.
    # j is in r9.
    movq    %r9, %r8
    shlq    $3, %r8
    addq    %r8, %rdx             # rdx = &B[k][j]

    movsd   (%rax), %xmm1         # xmm1 = A[k][i]
    mulsd   (%rdx), %xmm1         # xmm1 = A[k][i] * B[k][j]
    addsd   %xmm1, %xmm0          # xmm0 += xmm1

    incq    %r11
    cmpq    %r14, %r11
    jl      .L_k_rem

.L_end_k_rem:
    # Multiply by alpha
    # alpha is in ymm3. We need scalar.
    # Extract xmm3? ymm3 is [alpha, alpha, ...]. xmm3 is lower part.
    # We can just use mulsd with a memory operand if we store alpha, or move to xmm.
    # Since we have ymm3, we can do:
    # vmovsd %ymm3, %xmm1 ? No, vmovsd doesn't work that way.
    # We can use:
    # movsd %xmm3, %xmm1 ? No, we don't have alpha in xmm3, we have it in ymm3.
    # But ymm3 is built from xmm0 (original alpha).
    # We can just reload alpha from the stack? No, it's in xmm0 argument originally.
    # We broadcasted it to ymm3.
    # We can extract the double from ymm3.
    # Or simpler: we kept alpha in xmm0? No, we used xmm0 for broadcast.
    # Let's just use the fact that ymm3 has alpha in the low 64 bits.
    # We can do:
    # vmovq %xmm3, %rdx ? No.
    # Let's just load alpha from the argument location?
    # Arguments are no longer valid.
    # Let's save alpha in a register or memory earlier.
    # In the prologue:
    # movsd %xmm0, -8(%rbp) ? Or keep it in a register we don't use.
    # We used ymm3.
    # Let's just use:
    # vmovsd %ymm3, %xmm1  # This is invalid.
    # We need to get the scalar.
    # Actually, we can just use:
    # mulsd  -8(%rbp), %xmm0 ? If we stored alpha there.
    
    # Let's fix the prologue to store alpha on the stack or in a callee-saved reg.
    # We have r10, rbx used.
    # Let's use r15? No, r15 is n.
    # Let's use a memory slot.
    # In prologue:
    # subq $40, %rsp (extra 8 bytes)
    # movsd %xmm0, -8(%rbp)
    
    # For now, in this block, let's assume we can get it.
    # Since ymm3 = [alpha, alpha, alpha, alpha], the low 64 bits are alpha.
    # We can do:
    # vmovq %xmm3, %rax ? No, xmm3 is not a valid operand for vmovq if we want the low qword of ymm3?
    # vmovq %ymm3, %xmm1 ? Moves low 64 bits of ymm3 to xmm1? No, vmovq is 64-bit.
    # Let's just use:
    # movq %xmm3, %rax ? No.
    
    # Easiest: Store alpha on stack in prologue.
    
    # Let's assume we have alpha in memory at -8(%rbp).
    mulsd  -8(%rbp), %xmm0       # xmm0 = alpha * xmm0
    movsd  %xmm0, (%rbp)         # Store to B[i][j]

    incq    %r9
    jmp     .L_rem_loop

.L_next_i:
    incq    %rcx
    jmp     .L_i_loop

.L_done:
    vzeroupper
    vmovapd 32(%rsp), %ymm7
    vmovapd 16(%rsp), %ymm6
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Wait, the previous code had errors. I need to rewrite the whole file correctly based on the plan and fixing the register/operand issues.

# Corrected Full Implementation:

.text
.globl trmm
.p2align 4

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp           # 32 bytes for ymm6, ymm7 + 8 bytes for alpha
    vmovapd %ymm6, 24(%rsp)
    vmovapd %ymm7, 40(%rsp)

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rcx = A
    # %r8  = B

    # Save arguments
    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = B

    # Store alpha on stack for scalar use later
    movsd   %xmm0, -8(%rbp)   # alpha is at -8(%rbp)

    # Broadcast alpha to ymm3
    vmovddup %ymm3, %xmm0     # ymm3 = [alpha, alpha, alpha, alpha]

    # Check for trivial cases
    cmpq    $0, %r14
    jle     .L_done
    cmpq    $0, %r15
    jle     .L_done

    # Precompute strides
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        # rbx = m * 8 (stride of A in bytes)
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = n * 8 (stride of B in bytes)

    # Outer loop over rows i = 0 to m-1
    xorq    %rcx, %rcx        # rcx = i

.L_i_loop:
    cmpq    %r14, %rcx
    jge     .L_done

    # Compute number of vector chunks (4 doubles each)
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8         # r8 = n / 4
    xorq    %r9, %r9          # r9 = j_chunk

.L_j_loop:
    cmpq    %r8, %r9
    jge     .L_rem

    # j_offset in bytes = r9 * 32
    movq    %r9, %rax
    shlq    $5, %rax
    movq    %rax, %r11        # r11 = j_byte_offset

    # Compute store address &B[i][j_offset]
    # B[i][j] = B + i*n*8 + j*8
    movq    %rcx, %rax
    mulq    %r15              # rax = i * n
    leaq    (%r13, %rax, 8), %rax  # rax = B + i*n*8
    addq    %r11, %rax        # rax = B + i*n*8 + j_offset
    movq    %rax, %rdi        # rdi = store_addr
    vmovapd (%rax), %ymm0     # ymm0 = B[i][j_offset ... j_offset+3]

    # Initialize k loop: k starts at i+1
    leaq    1(%rcx), %rsi     # rsi = k = i + 1
    cmpq    %r14, %rsi
    jge     .L_store

    # Compute &A[k][i] for k = i+1
    # A[k][i] = A + (k*m + i)*8
    movq    %rsi, %rax
    mulq    %r14              # rax = k * m
    addq    %rcx, %rax        # rax = k * m + i
    leaq    (%r12, %rax, 8), %rax # rax = &A[k][i]

    # Compute &B[k][j_offset] for k = i+1
    # B[k][j] = B + k*n*8 + j_offset
    movq    %rsi, %rdx
    mulq    %r15              # rdx = k * n
    leaq    (%r13, %rdx, 8), %rdx # rdx = B + k*n*8
    addq    %r11, %rdx        # rdx = &B[k][j_offset]

.L_k_loop:
    vmovddup (%rax), %ymm2    # ymm2 = [A[k][i], ...]
    vmovapd  (%rdx), %ymm1    # ymm1 = B[k][j_offset ...]
    vmulpd   %ymm2, %ymm1, %ymm1 # ymm1 = A[k][i] * B[k][...]
    vaddpd   %ymm1, %ymm0, %ymm0 # ymm0 += ymm1
    addq     %rbx, %rax       # A ptr += m*8
    addq     %r10, %rdx       # B ptr += n*8
    incq     %rsi
    cmpq     %r14, %rsi
    jl       .L_k_loop

.L_store:
    vmulpd   %ymm3, %ymm0, %ymm0 # ymm0 = alpha * ymm0
    vmovapd  %ymm0, (%rdi)       # Store back
    incq     %r9              # j_chunk++
    jmp      .L_j_loop

.L_rem:
    # Handle remainder columns
    # j starts at (n/4) * 4
    movq    %r8, %rax
    shlq    $2, %rax
    movq    %rax, %r9           # r9 = j (column index)

.L_rem_loop:
    cmpq    %r15, %r9
    jge     .L_next_i

    # Compute &B[i][j]
    movq    %rcx, %rax
    mulq    %r15
    leaq    (%r13, %rax, 8), %rax # rax = B + i*n*8
    movq    %r9, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax             # rax = &B[i][j]
    movsd   (%rax), %xmm0          # xmm0 = B[i][j]
    movq    %rax, %rbp             # Save store address

    # Initialize k loop
    leaq    1(%rcx), %r11         # r11 = k
    cmpq    %r14, %r11
    jge     .L_end_k_rem

.L_k_rem:
    # Compute &A[k][i]
    movq    %r11, %rax
    mulq    %r14
    addq    %rcx, %rax
    leaq    (%r12, %rax, 8), %rax # rax = &A[k][i]

    # Compute &B[k][j]
    movq    %r11, %rdx
    mulq    %r15
    leaq    (%r13, %rdx, 8), %rdx # rdx = B + k*n*8
    # Add j*8
    movq    %r9, %r8
    shlq    $3, %r8
    addq    %r8, %rdx             # rdx = &B[k][j]

    movsd   (%rax), %xmm1         # xmm1 = A[k][i]
    mulsd   (%rdx), %xmm1         # xmm1 *= B[k][j]
    addsd   %xmm1, %xmm0          # xmm0 += xmm1

    incq    %r11
    cmpq    %r14, %r11
    jl      .L_k_rem

.L_end_k_rem:
    mulsd   -8(%rbp), %xmm0       # xmm0 *= alpha
    movsd   %xmm0, (%rbp)         # Store to B[i][j]

    incq    %r9
    jmp     .L_rem_loop

.L_next_i:
    incq    %rcx
    jmp     .L_i_loop

.L_done:
    vzeroupper
    vmovapd 40(%rsp), %ymm7
    vmovapd 24(%rsp), %ymm6
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
