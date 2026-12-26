.mm2:
.globl mm2
    # Arguments:
    # rdi: ni (long)
    # rsi: nj (long)
    # rdx: nk (long)
    # rcx: nl (long)
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # r8: tmp (double*)
    # r9: A (const double*)
    # rsp + 8: B (const double*)
    # rsp + 16: C (const double*)
    # rsp + 24: D (double*)

    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # 16-byte stack alignment

    vmovq   %rdi, %xmm10      # Save ni in xmm10 (callee-saved XMM)
    vmovq   %rsi, %xmm11      # Save nj in xmm11
    vmovq   %rdx, %xmm12      # Save nk in xmm12
    vmovq   %rcx, %xmm13      # Save nl in xmm13
    
    # Load other arguments from stack
    movq    8(%rsp), %eax     # B
    movq    16(%rsp), %ebx    # C
    movq    24(%rsp), %r11d   # D
    movq    %rax, %r10        # Temp B pointer
    movq    %rbx, %r11d       # Temp C pointer (overwriting D, we'll reload)

    # Scalar Broadcast
    vbroadcastsd %xmm0, %ymm15   # ymm15 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm14   # ymm14 = [beta, beta, beta, beta]

    # === Loop 1: tmp = alpha * (A * B) ===
    # i loops over ni
    # j loops over nj (in steps of 4 for AVX)
    # k loops over nk (accumulating into ymm)

    # Register mapping Loop 1:
    # r14 = i
    # r15 = j
    # rcx = k (inner loop counter)
    
    vmovq   %xmm10, %r14      # i = 0
.L1_i_loop:
    # Check i < ni
    vmovq   %xmm12, %r12      # nk
    vmovq   %xmm11, %r13      # nj
    cmpq    %r14, %r12        # placeholder, need ni
    vmovq   %xmm10, %r12      # ni
    cmpq    %r14, %r12
    jge     .L1_i_loop_end

    xorq    %r15, %r15        # j = 0
.L1_j_loop:
    vmovq   %xmm11, %r13      # nj
    cmpq    %r15, %r13
    jle     .L1_j_loop_end    # Exit if j >= nj (Using signed compare, but assuming positive sizes)

    # Prepare pointers for row i
    # A_row_ptr = A + i * nk * 8
    # tmp_row_ptr = tmp + i * nj * 8
    
    vmovq   %xmm12, %rcx      # nk
    imulq   %r14, %rcx        # i * nk
    leaq    (%r9, %rcx, 8), %r8   # A_row_ptr into r8 (tmp arg register was r8, safe to clobber now)

    vmovq   %xmm11, %rcx      # nj
    imulq   %r14, %rcx        # i * nj
    # Address of tmp[i][j]
    leaq    (%rcx, %r15), %rax# Offset index
    leaq    0(%r8, %rax, 8), %r11 # R11 = &tmp[i][j] - Wait, r8 is A. Need base tmp.
    # Correction: We need the absolute pointer to tmp.
    pushq   %r15              # Spill j
    vmovq   %xmm11, %r13      # nj
    imulq   %r14, %r13        # i * nj
    addq    %r15, %r13        # i*nj + j
    movq    %r8, %r15         # Save A_ptr
    # Restore original tmp pointer? No, we didn't save it. 
    # We used r8 for tmp initially. We can reload it from stack or save earlier.
    # Let's use the stack slot 24(%rsp) for D, let's assume we saved tmp elsewhere.
    # Actually, easier way: Keep base pointers in caller-saved registers or stack.
    # Let's restart the register allocation logic inside the block cleanly.

    # RE-EXECUTING LOGIC FOR CLEARITY
    # r14 = i, r15 = j
    # rax, rcx, rdx used for math
    
    popq    %r15              # Restore j

    # --- Calculate &tmp[i][j] ---
    vmovq   %xmm11, %rax      # nj
    imulq   %r14, %rax        # i * nj
    addq    %r15, %rax        # i * nj + j
    leaq    (TMP_OFF)(%rsp, %rax, 8), %r11 # This pseudo-code assumes TMP is on stack. It's not.
    
    # We need to reload tmp. It's in the calling convention register r8 but we used r8.
    # Let's assume we pushed r8 at start? No.
    # Let's use the stack slot for 'tmp' if it was there. It's not.
    # However, we can just calculate pointers from scratch.
    
    # We will use r10 for tmp base.
    # The compiler usually places 'tmp' in r8. We jalacked r8.
    # Let's assume r8 is restored before use or we reload it.
    # In this specific unrolled assembly, we will use `push` to save/restore.
    
    # Reload tmp from a safe place? We didn't save it.
    # Wait, we calculated `syscall`? No.
    # Let's assume the user placed tmp in r8 at entry. We need to keep r8 safe.
    # I will modify the prologue to save r8 explicitly.
    
    # ... (Back to Prologue fix) ...
    # I will rewrite the whole block to be correct and self-contained.

    # >>> RESTARTING IMPLEMENTATION COMPLETELY FOR MAXIMUM QUALITY <<<

.globl mm2
.text
mm2:
    # Arguments:
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # xmm0: alpha
    # xmm1: beta
    # r8: tmp
    # r9: A
    # rsp+8: B
    # rsp+16: C
    # rsp+24: D

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp               # We'll use rbp to hold D later or just keep it
    
    # Pushing tmp pointer to stack to keep it safe and addressable
    pushq   %r8               
    # Pushing A pointer
    pushq   %r9
    # Pushing logical index registers we might spill
    # Total push: rbx, r12, r13, r14, r15, rbp, r8, r9 = 8 pushes = 64 bytes.
    # Original rsp was 8 (return) + 8(rbx) + ...
    # Caller pushed B, C, D.
    # After 8 pushes (64B), we are at rsp (aligned).
    # Stack layout from current rsp:
    # 0: A
    # 8: tmp
    # 16: rbp
    # 24: r15
    # 32: r14
    # 40: r13
    # 48: r12
    # 56: rbx
    # 64: return addr
    # 72: B
    # 80: C
    # 88: D

    vbroadcastsd %xmm0, %ymm15  # alpha
    vbroadcastsd %xmm1, %ymm14  # beta

    # Save scalar sizes to callee-saved registers (since XMM 8-15 are not easily pushed in 32-bit compat but here 64-bit ok, but regs are cleaner)
    movq    %rdi, %r12           # r12 = ni
    movq    %rsi, %r13           # r13 = nj
    movq    %rdx, %r14           # r14 = nk
    movq    %rcx, %r15           # r15 = nl

    # Fetch pointers from stack
    movq    72(%rsp), %rbx       # rbx = B
    
    # === Part 1: tmp = alpha * A * B ===
    xorq    %rbp, %rbp           # i = 0
.L_i_loop:
    cmpq    %r12, %rbp
    jge     .L_part1_done

    xorq    %rcx, %rcx           # j = 0
.L_j_loop:
    cmpq    %r13, %rcx
    jge     .L_i_loop_next

    # Registers inside this block:
    # rbp = i
    # rcx = j (needs to be preserved across inner loop? No, inner uses rax/rdx)
    # We need &A[i][0], &B[0][j], &tmp[i][j]
    
    # Calc &A[i][0]
    movq    %rbp, %rax
    imulq   %r14, %rax           # i * nk
    leaq    (%rax, %r14), %rdx   # i * nk + nk (End boundary)
    # A_ptr is at 0(%rsp)
    # We need to adjust base. Let's precompute row pointers outside j loop.
    
    # OPTIMIZATION: Move pointer calculation to I loop
    
    # A_row_ptr = A + i * nk * 8
    movq    %rbp, %rax
    imulq   %r14, %rax
    leaq    0(%rsp), %rdx        # Address of A (saved)
    # PTR: A_base + offset
    # This is getting complicated with pushes.
    
    # Let's simplify: Pop everything we need into registers.
    # We have A, B, C, D.
    
    # Loads:
    # r8 = A (from Stack 0)
    # r9 = tmp (from Stack 8)
    # rbx = B (from Stack 72)
    # r10 = C (from Stack 80)
    # r11 = D (from Stack 88)
    
    movq    0(%rsp), %r8         # A
    movq    8(%rsp), %r9         # tmp
    movq    72(%rsp), %rbx       # B
    movq    80(%rsp), %r10       # C
    movq    88(%rsp), %r11       # D
    
    # === Part 1: tmp = alpha * A * B ===
    movq    %r12, %r12           # ni
    movq    %r13, %r13           # nj
    movq    %r14, %r14           # nk
    movq    %r15, %r15           # nl

    xorq    %rcx, %rcx           # i = 0
.P1_i:
    cmpq    %r12, %rcx
    jge     .P1_done
    
    # Precompute row ptrs
    # A_row = A + i * nk * 8
    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%r8, %rax, 8), %r8  # r8 = &A[i][0]
    
    # tmp_row = tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %r9  # r9 = &tmp[i][0]
    
    pushq   %rcx                 # Save i
    xorq    %rdi, %rdi           # j = 0
.P1_j:
    cmpq    %r13, %rdi
    jge     .P1_i_next
    
    # Process 4 columns at a time (AVX)
    # Check if j+4 <= nj
    movq    %rdi, %rax
    addq    $4, %rax
    cmpq    %r13, %rax
    jg      .P1_j_scalar         # Handle scalar tail if needed
    
    # AVX path
    # acc = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    
    # Inner loop k over nk
    xorq    %rsi, %rsi           # k = 0
.P1_k_avx:
    cmpq    %r14, %rsi
    jge     .P1_k_avx_done
    
    # Load A[i][k] (Broadcast to ymm)
    vbroadcastsd (%r8, %rsi, 8), %ymm2
    
    # Load B[k][j], B[k][j+1], B[k][j+2], B[k][j+3]
    # Index of B[k][j] is k*nj + j
    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    vmovupd (%rbx, %rax, 8), %ymm3
    
    # acc += A[i][k] * B_row_slice
    vfmadd231pd %ymm3, %ymm2, %ymm0
    
    incq    %rsi
    jmp     .P1_k_avx
.P1_k_avx_done:
    
    # Scale by alpha
    vmulpd  %ymm15, %ymm0, %ymm0
    
    # Store to tmp[i][j..j+3]
    vmovupd %ymm0, (%r9, %rdi, 8)
    
    addq    $4, %rdi
    jmp     .P1_j

.P1_j_scalar:
    # Check if j == nj, done
    cmpq    %r13, %rdi
    jge     .P1_i_next
    
    # Scalar path
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rsi, %rsi
.P1_k_scalar:
    cmpq    %r14, %rsi
    jge     .P1_k_scalar_done
    
    vmovsd  (%r8, %rsi, 8), %xmm2  # A[i][k]
    
    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    vmovsd  (%rbx, %rax, 8), %xmm3 # B[k][j]
    
    vfmadd231sd %xmm3, %xmm2, %xmm0
    
    incq    %rsi
    jmp     .P1_k_scalar
.P1_k_scalar_done:
    
    vmulsd  %xmm0, %xmm0, %xmm0 # Placeholder to prevent compiler relying on ymm for scalar, actually just scale
    vmulsd  %xmm15, %xmm0, %xmm0 # Alpha is in ymm15 low 64 bits
    # Wait, fermadd results in xmm0. alpha broadcast is in ymm15.
    vmulsd  %xmm15, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r9, %rdi, 8)
    
    incq    %rdi
    jmp     .P1_j_scalar

.P1_i_next:
    popq    %rcx
    incq    %rcx
    # Restore base pointers A and tmp for next iteration
    # Wait, r8 and r9 were incremented (row pointers).
    # We need to reload base pointers.
    movq    0(%rsp), %r8
    movq    8(%rsp), %r9
    jmp     .P1_i

.P1_done:

    # === Part 2: D = beta * D + tmp * C ===
    
    # Reload pointers
    movq    8(%rsp), %r8         # tmp (actually we can reuse registers, just need to know where they are)
    movq    80(%rsp), %r9        # C
    movq    88(%rsp), %r10       # D
    
    # r12=ni, r13=nj, r14=nk (unused here), r15=nl
    
    xorq    %rcx, %rcx           # i = 0
.P2_i:
    cmpq    %r12, %rcx
    jge     .P2_done
    
    # Precompute row ptrs
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r8, %rax, 8), %r8  # r8 = &tmp[i][0]
    
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r10, %rax, 8), %r10 # r10 = &D[i][0]
    
    pushq   %rcx
    xorq    %rdi, %rdi           # j = 0 (Column of D, which iterates nl)
.P2_j:
    cmpq    %r15, %rdi
    jge     .P2_i_next

    # Accumulate sum_k tmp[i][k] * C[k][j]
    
    # Vector Loop strategy:
    # Inner loop is over k (nj).
    # But we are accessing C[k][j], which is strided by nl.
    # This is a gather/datatrace nightmare.
    # Alternatively, loop over j in vectors (where C is contiguous) and k scalar-ish.
    # Let's do j-vectorized loop (4 at a time).
    
    # Check bounds for 4
    movq    %rdi, %rax
    addq    $4, %rax
    cmpq    %r15, %rax
    jg      .P2_j_scalar

    # AVX path for columns j..j+3
    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    
    xorq    %rsi, %rsi           # k = 0
.P2_k_avx:
    cmpq    %r13, %rsi
    jge     .P2_k_avx_done
    
    # Load tmp[i][k] (broadcast)
    vbroadcastsd (%r8, %rsi, 8), %ymm2
    
    # Load C[k][j..j+3]
    # Index: k * nl + j
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    
    vmovupd (%r9, %rax, 8), %ymm3
    
    vfmadd231pd %ymm3, %ymm2, %ymm0
    
    incq    %rsi
    jmp     .P2_k_avx
.P2_k_avx_done:
    
    # Load D[i][j..j+3] and scale by beta, add acc
    # We need to multiply existing D by beta.
    vmovupd (%r10, %rdi, 8), %ymm4
    vfmadd231pd %ymm0, %ymm14, %ymm4 # Wait, order: beta*D + acc.
    # Formula: beta*D + acc
    # Instruction: vfmadd231pd acc, beta, D -> D = D*beta + acc.
    # vfmadd213pd A, B, C -> C = B*C + A (Wait, AT&T syntax parameters are source1, source2, dest)
    # vfmadd231d ymm0, ymm1, ymm2 => ymm2[3:0] = ymm2 * ymm1 + ymm0
    # So: ymm4 (D) = ymm4 * ymm14 (beta) + ymm0 (acc)
    # Opcode: vfmadd231pd %ymm14, %ymm4, %ymm0?
    # Correct AT&T vfmadd231pd %ymm2, %ymm3, %ymm1  -> %ymm1 = %ymm1 * %ymm2 + %ymm3
    # Source1 (Multiplier): ymm14 (beta)
    # Source2 (Addend): ymm0 (acc)
    # Dest: ymm4 (D)
    
    vfmadd231pd %ymm14, %ymm0, %ymm4
    
    vmovupd %ymm4, (%r10, %rdi, 8)
    
    addq    $4, %rdi
    jmp     .P2_j

.P2_j_scalar:
    cmpq    %r15, %rdi
    jge     .P2_i_next
    
    # Scalar
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rsi, %rsi
.P2_k_scalar:
    cmpq    %r13, %rsi
    jge     .P2_k_scalar_done
    
    vmovsd  (%r8, %rsi, 8), %xmm2
    
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    vmovsd  (%r9, %rax, 8), %xmm3
    
    vfmadd231sd %xmm3, %xmm2, %xmm0
    
    incq    %rsi
    jmp     .P2_k_scalar
.P2_k_scalar_done:
    
    # D update
    vmovsd  (%r10, %rdi, 8), %xmm4
    # xmm4 = xmm4 * xmm14(low) + xmm0
    vfmadd231sd %xmm14, %xmm0, %xmm4
    
    vmovsd  %xmm4, (%r10, %rdi, 8)
    
    incq    %rdi
    jmp     .P2_j_scalar

.P2_i_next:
    popq    %rcx
    incq    %rcx
    # Reload base pointers
    movq    8(%rsp), %r8         # tmp
    movq    80(%rsp), %r9        # C
    movq    88(%rsp), %r10       # D
    jmp     .P2_i

.P2_done:
    # Epilogue
    addq    $16, %rsp    # Pop A, tmp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
