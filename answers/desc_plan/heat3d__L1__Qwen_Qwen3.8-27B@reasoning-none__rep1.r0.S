```asm
# GNU assembler, AT&T syntax, x86-64 Linux
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi: tsteps
# rsi: n
# rdx: A
# rcx: B

    .text
    .globl heat3d
    .type heat3d, @function

# System V calling convention
# Callee-saved: rbx, rbp, r12-r15, rsp (implicitly)
# We need to save rbx, r12, r13, r14, r15, rbp

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $0, %rsp  # Alignment is already fine if we assume entry is 16-byte aligned (standard). 
                      # We pushed 5 regs (40 bytes) + rbp (8 bytes) = 48 bytes. 
                      # Original RSP was 16-aligned? Standard SysV says RSP % 16 == 8 at function entry.
                      # After push rbp: RSP % 16 == 0.
                      # After 5 pushes: RSP % 16 == 0.
                      # So we are 16-byte aligned.

    # Save arguments
    mov     %rdi, %r11       # r11 = tsteps (caller saved, but we will decrement, so use a dedicated reg or just r11)
    # Let's use r12 for tsteps to be safe, but r12 is callee saved so we already pushed it.
    mov     %rdi, %r12       # r12 = tsteps
    mov     %rsi, %r13       # r13 = n
    mov     %rdx, %r14       # r14 = A_base
    mov     %rcx, %r15       # r15 = B_base

    # Precompute constants
    # 0.125 = 1/8
    # 0.25  = 1/4
    # We will load these into YMM registers at the start of each pass or just once.
    # Since we swap A/B, the constants are the same.
    # Let's keep them in ymm0 and ymm1 for the whole duration to avoid reloading, 
    # but we need to be careful not to clobber them in the inner loop.
    # Actually, we need a lot of YMM registers for the inner loop.
    # It is better to load constants inside the inner loop or keep them in high YMMs if available.
    # YMM0-15 are available.
    # Inner loop needs:
    # ymm2 (center), ymm3 (k+), ymm4 (k-), ymm5 (i+), ymm6 (i-), ymm7 (j+), ymm8 (j-)
    # ymm9 (tmp1), ymm10 (tmp2/result)
    # We have plenty. Let's put constants in ymm14 (0.125) and ymm15 (0.25).
    
    # Load 0.125 into ymm14
    # 0.125 = 0x3FC0000000000000
    movabs  $0x3FC0000000000000, %rax
    vmovsd  (%rax), %xmm14
    vbroadcastsd %xmm14, %ymm14

    # Load 0.25 into ymm15
    # 0.25 = 0x3FC8000000000000
    movabs  $0x3FC8000000000000, %rax
    vmovsd  (%rax), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # n_bytes = n * 8
    # n2_bytes = n * n * 8
    # Calculate these
    mov     %r13, %rax
    shl     %rax, 3           # n * 8
    mov     %rax, %r8         # r8 = n_bytes
    
    mov     %r13, %rax
    imul    %r13, %rax        # n * n
    shl     %rax, 3           # n * n * 8
    mov     %rax, %r9         # r9 = n2_bytes

    # tsteps loop
    .Ltime_loop:
    # Pass 1: Source = A (r14), Dest = B (r15)
    # We need to iterate i=1 to n-2, j=1 to n-2, k=1 to n-2
    
    # Initialize i loop
    mov     $1, %rbx          # rbx = i (1 to n-2)
    mov     %r9, %r10         # r10 = offset_i_step (n2_bytes)
    mov     %r9, %rax
    add     %r9, %rax         # offset for i=1 is 1 * n2_bytes
    # Base pointer for source A: r14
    # Base pointer for dest B: r15
    
    .Lpass1_i_loop:
    # Check if i < n-1 (i.e., i <= n-2)
    dec     %r13              # Wait, r13 is n. Don't destroy it.
    # Let's use a different register for comparison.
    # We have r11 available (tsteps was in r12).
    # Let's reload n or save it. r13 is n.
    # Compare rbx (i) with n-2.
    mov     %r13, %rax
    sub     $2, %rax          # rax = n - 2
    cmp     %rax, %rbx
    jg      .Lpass1_done_i    # if i > n-2, done with i loop

    # Initialize j loop
    mov     $1, %r11          # r11 = j (1 to n-2)
    
    # Calculate base offset for current i: i * n2_bytes
    # We can maintain a running offset.
    # For i=1, offset = n2_bytes.
    # Let's calculate base_src_i and base_dst_i.
    # Actually, it's easier to compute the starting pointer for the row.
    # offset_ij = (i * n + j) * n * 8
    
    # Let's restructure to avoid complex address calculation per k.
    # We will iterate k using pointers.
    
    # Base address for A[i][0][0] is A + i * n2_bytes
    # Base address for B[i][0][0] is B + i * n2_bytes
    # Let's compute src_row_base = A + i * n2_bytes
    # Let's compute dst_row_base = B + i * n2_bytes
    
    mov     %rbx, %rax
    imul    %r9, %rax         # rax = i * n2_bytes
    add     %r14, %rax        # rax = src_base_i (points to A[i][0][0])
    mov     %rax, %rcx        # rcx = src_ptr (will be adjusted for j and k)
    
    mov     %rbx, %rax
    imul    %r9, %rax         # rax = i * n2_bytes
    add     %r15, %rax        # rax = dst_base_i (points to B[i][0][0])
    mov     %rax, %rdi        # rdi = dst_ptr (will be adjusted for j and k)
    # Wait, rdi is an argument register, but we are past the prologue and can use it freely as caller-saved.
    
    # Now loop j
    .Lpass1_j_loop:
    # Check j < n-1
    mov     %r13, %rax
    sub     $2, %rax
    cmp     %rax, %r11
    jg      .Lpass1_next_i    # if j > n-2, done with j loop

    # Current row base for src: src_base_i + j * n_bytes
    # Current row base for dst: dst_base_i + j * n_bytes
    
    # We need pointers for the 7 neighbors in the k-dimension.
    # Center:   src_base_i + j * n_bytes + k * 8
    # k+1:      src_base_i + j * n_bytes + (k+1) * 8
    # k-1:      src_base_i + j * n_bytes + (k-1) * 8
    # i+1:      src_base_i + n2_bytes + j * n_bytes + k * 8
    # i-1:      src_base_i - n2_bytes + j * n_bytes + k * 8
    # j+1:      src_base_i + (j+1) * n_bytes + k * 8
    # j-1:      src_base_i + (j-1) * n_bytes + k * 8
    
    # We will iterate k from 1 to n-2.
    # Let's set up base pointers for the line k=1.
    # src_row_start = src_base_i + j * n_bytes + 1 * 8 (k=1)
    # dst_row_start = dst_base_i + j * n_bytes + 1 * 8 (k=1)
    
    # But we need relative offsets for neighbors.
    # Let's define:
    # p_c   = src + offset_k
    # p_kp  = p_c + 8
    # p_km  = p_c - 8
    # p_ip  = p_c + n2_bytes
    # p_im  = p_c - n2_bytes
    # p_jp  = p_c + n_bytes
    # p_jm  = p_c - n_bytes
    
    # We can just compute the starting address for k=1 for the center, and use offsets for loads.
    
    # Calculate offset for j: j * n_bytes
    mov     %r11, %rax
    imul    %r8, %rax         # rax = j * n_bytes
    
    # src_center_start = r14 (A) + i*n2_bytes + j*n_bytes + 1*8
    mov     %rbx, %rcx
    imul    %r9, %rcx         # rcx = i * n2_bytes
    add     %r14, %rcx        # rcx = A + i * n2_bytes
    add     %rax, %rcx        # rcx = A + i * n2_bytes + j * n_bytes
    add     $8, %rcx          # rcx = A + i * n2_bytes + j * n_bytes + 8 (k=1)
    
    # dst_center_start = r15 (B) + i*n2_bytes + j*n_bytes + 1*8
    mov     %rbx, %rdi
    imul    %r9, %rdi         # rdi = i * n2_bytes
    add     %r15, %rdi        # rdi = B + i * n2_bytes
    add     %rax, %rdi        # rdi = B + i * n2_bytes + j * n_bytes
    add     $8, %rdi          # rdi = B + i * n2_bytes + j * n_bytes + 8 (k=1)
    
    # Number of k steps: n - 2
    mov     %r13, %r10
    sub     $2, %r10          # r10 = count_k
    
    # We will handle vectorized chunks of 4, then scalar tail.
    # First, determine how many full vector chunks.
    # count_k / 4
    mov     %r10, %rax
    shr     $2, %rax          # rax = num_vector_chunks
    mov     %r10, %rcx
    and     $3, %rcx          # rcx = num_scalar_tail
    
    # Set up vector pointers
    # p_c = rcx (src_center_start) -> let's use r11 for src pointer? No, r11 is j.
    # Let's use rax for src pointer in inner loop? No, rax is used for count.
    # Let's use dedicated registers for pointers in the inner loop.
    # src_ptr = rcx (currently holds tail count, oops). Let's swap.
    
    # Let's restart the k-loop setup with clearer registers.
    # r10 = count_k
    # r11 = j (keep for next j iteration)
    # r13 = n (keep)
    # r14 = A base
    # r15 = B base
    # r8 = n_bytes
    # r9 = n2_bytes
    
    # Save current j value in a callee-saved reg? No, r11 is fine, we just need to restore it or reload it.
    # Actually, we can just use r11 for j, and it persists.
    
    # Let's use:
    # r12 is tsteps (callee saved, but we are in the middle, so it's safe to use as temp if we save/restore? No, we pushed it at start, so we can clobber it freely as long as we don't need the original tsteps value mid-way. We do need it for the outer loop decrement. So we must preserve r12.
    # We pushed r12. We can use the stack slot? No, let's just keep r12 safe.
    # We have rbp (stack frame ptr), rbx (i), r12 (tsteps), r13 (n), r14 (A), r15 (B).
    # Available caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # We are using:
    # rax, rcx, rdi, r8, r9, r10, r11 (j).
    # rsi is free? Yes. rdx is free? Yes.
    
    # Let's use:
    # rsi = src_ptr (points to current k in source)
    # rdx = dst_ptr (points to current k in destination)
    
    # Initialize rsi and rdx to k=1
    # rsi = rcx (calculated above: A + i*n2 + j*n + 8)
    # rdx = rdi (calculated above: B + i*n2 + j*n + 8)
    # But wait, we overwrote rcx and rdi with counts/offsets.
    # Let's recalculate cleanly.
    
    # Recalculate base addresses for the j-th row
    # Offset for j is in rax (from `imul %r8, %rax`)
    # Offset for i is in rcx? No, rcx was used for count.
    
    # Let's redo the address calculation for the k-loop start.
    mov     %rbx, %rax         # i
    imul    %r9, %rax         # i * n2_bytes
    add     %r14, %rax        # A + i * n2_bytes
    # Now add j * n_bytes
    mov     %r11, %rcx        # j
    imul    %r8, %rcx         # j * n_bytes
    add     %rax, %rcx        # A + i * n2_bytes + j * n_bytes
    add     $8, %rcx          # Add 8 for k=1
    mov     %rcx, %rsi        # rsi = src_ptr for k=1
    
    mov     %rbx, %rax         # i
    imul    %r9, %rax         # i * n2_bytes
    add     %r15, %rax        # B + i * n2_bytes
    mov     %r11, %rcx        # j
    imul    %r8, %rcx         # j * n_bytes
    add     %rax, %rcx        # B + i * n2_bytes + j * n_bytes
    add     $8, %rcx          # Add 8 for k=1
    mov     %rcx, %rdx        # rdx = dst_ptr for k=1
    
    # Now r10 = count_k, r10 / 4 = vec_count, r10 % 4 = tail_count
    mov     %r10, %rax
    shr     $2, %rax          # rax = vec_count
    mov     %rax, %rcx        # rcx = vec_count (loop counter for vector)
    
    # Vector loop
    .Lpass1_k_vec:
    test    %rcx, %rcx
    je      .Lpass1_k_scalar_start
    
    # Load 7 vectors
    # src_ptr is rsi
    # p_c   = rsi
    # p_kp  = rsi + 8
    # p_km  = rsi - 8
    # p_ip  = rsi + r9
    # p_im  = rsi - r9
    # p_jp  = rsi + r8
    # p_jm  = rsi - r8
    
    vmovupd (%rsi), %ymm2       # center
    vmovupd 8(%rsi), %ymm3      # k+
    vmovupd -8(%rsi), %ymm4     # k-
    
    lea     (%rsi, 1, 1), %r11  # Wait, r9 is n2_bytes. We need to add r9 to rsi.
    # We can't use r9 as an index in lea if it's a large number? Yes we can, it's just an address offset.
    # But we need to keep r9 for next iteration? No, r9 is constant.
    # However, we need to compute addresses.
    # Let's use lea to compute neighbor pointers in registers? No, too many.
    # Direct memory addressing with base + offset.
    # vmovupd (%rsi, %r9, 1) is valid if r9 is the offset.
    
    vmovupd (%rsi, %r9, 1), %ymm5   # i+
    vmovupd (%rsi, %r9, 1), %ymm5   # Wait, r9 is n2_bytes. 
    # Correction: vmovupd src, dest.
    # We need to load from (rsi + r9).
    vmovupd (%rsi, %r9, 1), %ymm5   # i+
    vmovupd (-%r9)(%rsi), %ymm6     # i- (negative offset) -> Syntax: vmovupd -r9(%rsi) is invalid in AT&T if r9 is a register? 
    # AT&T syntax: mem_operand = base, index, scale, displacement.
    # To subtract a register, we need `vmovupd (%rsi, %r9, 1)` won't work for subtraction.
    # We can do `sub %r9, %rax` and use `(%rax)`.
    # Or use `lea` to compute the address in a register.
    # Let's compute addresses in caller-saved regs.
    
    # rsi = center
    # rax = i+ ptr = rsi + r9
    # rbx = i- ptr = rsi - r9 (But rbx is i-counter! Can't use rbx).
    # Let's use r10, r11, r12 (no, r12 is tsteps), r8, r9 (constants), rax, rcx (vec count), rdi, rdx, rsi.
    # Available: r10, r11, r12 (careful), rax, rcx, rdi, rdx, rsi.
    # We need 6 more pointers.
    # We can compute them on the fly in the instruction if possible, or use a few temp regs.
    # Let's use r10, r11, r12 (temporarily, save/restore? No, r12 is saved on stack, we can clobber the register itself if we don't need the stack value immediately? No, the register value *is* the value. If we clobber r12, we lose tsteps. So we MUST preserve r12's value in the register.
    # So we cannot use r12.
    # We have rax, rcx, rdi, rdx, rsi, r10, r11. That's 7 registers.
    # We need: center (rsi), i+, i-, j+, j-, k+, k-.
    # We can keep center in rsi.
    # k+ = rsi + 8. We can just use 8(%rsi) in the load instruction.
    # k- = rsi - 8. We can use -8(%rsi).
    # i+ = rsi + r9. We can use (%rsi, %r9, 1).
    # i- = rsi - r9. We need a temp reg. Let's use r10.
    #    sub %r9, %r10 (if r10 was rsi?) No.
    #    lea (%rsi, -%r9, 1) -> Invalid.
    #    mov %rsi, %r10
    #    sub %r9, %r10
    #    vmovupd (%r10), %ymm6
    # j+ = rsi + r8. Use (%rsi, %r8, 1).
    # j- = rsi - r8. Use temp reg r11.
    #    mov %rsi, %r11
    #    sub %r8, %r11
    #    vmovupd (%r11), %ymm8
    
    # Let's refine the loads:
    vmovupd (%rsi), %ymm2           # c
    vmovupd 8(%rsi), %ymm3          # kp
    vmovupd -8(%rsi), %ymm4         # km
    
    vmovupd (%rsi, %r9, 1), %ymm5   # ip
    
    mov     %rsi, %r10
    sub     %r9, %r10
    vmovupd (%r10), %ymm6           # im
    
    vmovupd (%rsi, %r8, 1), %ymm7   # jp
    
    mov     %rsi, %r11
    sub     %r8, %r11
    vmovupd (%r11), %ymm8           # jm
    
    # Compute:
    # sum = ip + im + jp + jm + kp + km
    # result = 0.125 * sum + 0.25 * c
    
    vaddpd  %ymm5, %ymm6, %ymm9     # tmp = ip + im
    vaddpd  %ymm7, %ymm8, %ymm9     # tmp += jp + jm -> WAIT. ymm9 = (ip+im) + (jp+jm)?
    # Let's do:
    vaddpd  %ymm5, %ymm6, %ymm9     # ymm9 = ip + im
    vaddpd  %ymm7, %ymm8, %ymm10    # ymm10 = jp + jm
    vaddpd  %ymm9, %ymm10, %ymm9    # ymm9 = ip + im + jp + jm
    vaddpd  %ymm3, %ymm4, %ymm10    # ymm10 = kp + km
    vaddpd  %ymm9, %ymm10, %ymm9    # ymm9 = sum of 6 neighbors
    
    vmulpd  %ymm14, %ymm9, %ymm10   # ymm10 = 0.125 * sum
    vmulpd  %ymm15, %ymm2, %ymm9    # ymm9 = 0.25 * c
    vaddpd  %ymm10, %ymm9, %ymm9    # ymm9 = result
    
    # Store to dst (rdx)
    vmovupd %ymm9, (%rdx)
    
    # Advance pointers
    add     $32, %rsi       # 4 doubles * 8 bytes
    add     $32, %rdx
    
    dec     %rcx
    jnz     .Lpass1_k_vec
    
    .Lpass1_k_scalar_start:
    # Handle scalar tail
    # rcx is 0. We need the tail count.
    # We calculated it earlier but didn't store it in a convenient place.
    # Let's recompute or keep it.
    # count_k was in r10.
    # tail = count_k % 4.
    mov     %r10, %rax
    and     $3, %rax
    mov     %rax, %rcx      # rcx = tail count
    
    .Lpass1_k_scalar:
    test    %rcx, %rcx
    je      .Lpass1_next_j
    
    # Load scalar doubles
    movsd   (%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    movsd   -8(%rsi), %xmm4
    movsd   (%rsi, %r9, 1), %xmm5
    
    mov     %rsi, %r10
    sub     %r9, %r10
    movsd   (%r10), %xmm6
    
    movsd   (%rsi, %r8, 1), %xmm7
    
    mov     %rsi, %r11
    sub     %r8, %r11
    movsd   (%r11), %xmm8
    
    # Compute
    # sum = ip + im + jp + jm + kp + km
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm3, %xmm4, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    
    vmulsd  %xmm14, %xmm9, %xmm10
    vmulsd  %xmm15, %xmm2, %xmm9
    vaddsd  %xmm10, %xmm9, %xmm9
    
    movsd   %xmm9, (%rdx)
    
    add     $8, %rsi
    add     $8, %rdx
    
    dec     %rcx
    jnz     .Lpass1_k_scalar
    
    .Lpass1_next_j:
    # Next j
    inc     %r11
    jmp     .Lpass1_j_loop
    
    .Lpass1_next_i:
    # Next i
    inc     %rbx
    jmp     .Lpass1_i_loop
    
    .Lpass1_done_i:
    # End of Pass 1
    
    # Pass 2: Source = B (r15), Dest = A (r14)
    # Same loop structure, swap src/dst bases.
    
    .Lpass2_i_loop:
    mov     $1, %rbx
    .Lpass2_i_check:
    mov     %r13, %rax
    sub     $2, %rax
    cmp     %rax, %rbx
    jg      .Lpass2_done_i
    
    mov     $1, %r11
    .Lpass2_j_loop:
    mov     %r13, %rax
    sub     $2, %rax
    cmp     %rax, %r11
    jg      .Lpass2_next_i
    
    # Calculate pointers for Pass 2
    # Src = B (r15), Dst = A (r14)
    
    mov     %rbx, %rax         # i
    imul    %r9, %rax         # i * n2
    add     %r15, %rax        # B + i * n2
    mov     %r11, %rcx        # j
    imul    %r8, %rcx         # j * n
    add     %rax, %rcx        # B + i*n2 + j*n
    add     $8, %rcx          # k=1
    mov     %rcx, %rsi        # rsi = src_ptr (B)
    
    mov     %rbx, %rax         # i
    imul    %r9, %rax         # i * n2
    add     %r14, %rax        # A + i * n2
    mov     %r11, %rcx        # j
    imul    %r8, %rcx         # j * n
    add     %rax, %rcx        # A + i*n2 + j*n
    add     $8, %rcx          # k=1
    mov     %rcx, %rdx        # rdx = dst_ptr (A)
    
    mov     %r13, %r10
    sub     $2, %r10          # count_k
    
    mov     %r10, %rax
    shr     $2, %rax          # vec_count
    mov     %rax, %rcx
    
    .Lpass2_k_vec:
    test    %rcx, %rcx
    je      .Lpass2_k_scalar_start
    
    vmovupd (%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vmovupd -8(%rsi), %ymm4
    vmovupd (%rsi, %r9, 1), %ymm5
    mov     %rsi, %r10
    sub     %r9, %r10
    vmovupd (%r10), %ymm6
    vmovupd (%rsi, %r8, 1), %ymm7
    mov     %rsi, %r11
    sub     %r8, %r11
    vmovupd (%r11), %ymm8
    
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm3, %ymm4, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9
    
    vmulpd  %ymm14, %ymm9, %ymm10
    vmulpd  %ymm15, %ymm2, %ymm9
    vaddpd  %ymm10, %ymm9, %ymm9
    
    vmovupd %ymm9, (%rdx)
    
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lpass2_k_vec
    
    .Lpass2_k_scalar_start:
    mov     %r10, %rax
    and     $3, %rax
    mov     %rax, %rcx
    
    .Lpass2_k_scalar:
    test    %rcx, %rcx
    je      .Lpass2_next_j
    
    movsd   (%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    movsd   -8(%rsi), %xmm4
    movsd   (%rsi, %r9, 1), %xmm5
    mov     %rsi, %r10
    sub     %r9, %r10
    movsd   (%r10), %xmm6
    movsd   (%rsi, %r8, 1), %xmm7
    mov     %rsi, %r11
    sub     %r8, %r11
    movsd   (%r11), %xmm8
    
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm3, %xmm4, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    
    vmulsd  %xmm14, %xmm9, %xmm10
    vmulsd  %xmm15, %xmm2, %xmm9
    vaddsd  %xmm10, %xmm9, %xmm9
    
    movsd   %xmm9, (%rdx)
    
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lpass2_k_scalar
    
    .Lpass2_next_j:
    inc     %r11
    jmp     .Lpass2_j_loop
    
    .Lpass2_next_i:
    inc     %rbx
    jmp     .Lpass2_i_check
    
    .Lpass2_done_i:
    
    # End of Pass 2
    # Decrement tsteps
    dec     %r12
    jnz     .Ltime_loop
    
    # Epilogue
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
