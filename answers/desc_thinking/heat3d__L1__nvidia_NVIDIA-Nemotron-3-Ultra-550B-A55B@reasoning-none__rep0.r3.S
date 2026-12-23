.section .rodata
.align 32
cst_0_125:
    .quad 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000
cst_2_0:
    .quad 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000

.text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    # void heat3d(long tsteps, long n, double *A, double *B)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r13        # r13 = A base
    movq    %rcx, %r12        # r12 = B base

    # Precompute n^2 (elements per plane)
    movq    %r14, %rax
    imulq   %r14, %rax        # rax = n * n
    movq    %rax, %rbp        # rbp = n^2

    # Load constants into YMM registers
    vmovapd cst_0_125(%rip), %ymm15   # ymm15 = 0.125
    vmovapd cst_2_0(%rip),   %ymm14   # ymm14 = 2.0

.L_tsteps_loop:
    # ---------------------------------------------------------
    # Step 1: Compute B from A
    # ---------------------------------------------------------
    movq    $1, %rbx            # i = 1
.L_i_loop_B:
    cmpq    %r14, %rbx
    jge     .L_i_loop_B_end     # if i >= n, exit
    leaq    -1(%r14), %rax      # rax = n - 1
    cmpq    %rbx, %rax
    jle     .L_i_loop_B_end     # if i >= n-1, exit

    # Precompute base offset for this i-plane: i * n^2
    movq    %rbx, %rax
    imulq   %rbp, %rax          # rax = i * n^2
    leaq    (%r13,%rax,8), %r8  # r8 = &A[i][0][0]
    leaq    (%r12,%rax,8), %r9  # r9 = &B[i][0][0]

    movq    $1, %rdi            # j = 1
.L_j_loop_B:
    cmpq    %r14, %rdi
    jge     .L_j_loop_B_end
    leaq    -1(%r14), %rax
    cmpq    %rdi, %rax
    jle     .L_j_loop_B_end

    # Precompute row offset: j * n
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = j * n
    leaq    (%r8,%rax,8), %r10  # r10 = &A[i][j][0] (A_row_base)
    leaq    (%r9,%rax,8), %r11  # r11 = &B[i][j][0] (B_row_base)

    # Precompute strides in bytes
    movq    %r14, %rdx
    shlq    $3, %rdx            # rdx = n * 8 (j-stride bytes)
    movq    %rbp, %rsi
    shlq    $3, %rsi            # rsi = n^2 * 8 (i-stride bytes)
    leaq    -4(%r14), %rcx      # rcx = n - 4 (max k for vector start: k <= n-4)

    movq    $1, %rax            # k = 1

.L_k_loop_B_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_B_scalar  # if k > n-4, goto scalar

    # Load center, k-1, k+1
    vmovupd (%r10,%rax,8), %ymm0     # ymm0 = A_c (center)
    vmovupd -8(%r10,%rax,8), %ymm1   # ymm1 = A_k-1
    vmovupd 8(%r10,%rax,8), %ymm2    # ymm2 = A_k+1

    # j+1, j-1
    leaq    (%r10,%rax,8), %r8       # r8 = &A[i][j][k] (temp base for indexed addressing)
    vmovupd (%r8,%rdx), %ymm3        # ymm3 = A_j+1
    leaq    -1(%rdx), %r9            # r9 = j_stride - 1? No, need base - j_stride.
                                     # Use base r8, index rdx, scale 1, disp -8 for j-1? No.
                                     # Address = r8 + rdx*1 for j+1.
                                     # Address = r8 - rdx*1 for j-1. Scale cannot be -1.
    vmovupd -8(%r8,%rdx), %ymm4      # ymm4 = A_j-1 (base r8, index rdx, scale 1, disp -8)
                                     # Wait: r8 = &A[i][j][k]. A[i][j-1][k] = &A[i][j][k] - n*8 = r8 - rdx.
                                     # We need r8 - rdx. x86 addressing: base + index*scale + disp.
                                     # Use base=r8, index=rdx, scale=1, disp=0 -> r8+rdx (j+1).
                                     # Use base=r8, index=rdx, scale=1, disp=-16? No.
                                     # Cannot do base - index directly with scale 1.
    # Correction: Use a register for negative stride or subtract.
    # Simplest: compute address in register for j-1 and i-1.
    # But we are inside loop. Let's use lea for address calculation.
    # Actually, vmovupd (%r8, %rdx), %ymm3 is r8 + rdx.
    # vmovupd -8(%r8, %rdx) is r8 + rdx - 8. Wrong.
    # We need r8 - rdx.
    # x86 does not support base - index*scale.
    # Options:
    # 1. Keep negative strides in registers (neg_rdx, neg_rsi).
    # 2. Use lea to compute address into a register, then use (reg).
    # 3. Use base=r8, index=rdx, scale=1, disp=0 for j+1.
    #    For j-1: base=r8, index=rdx, scale=1, disp=-8? No, r8 + rdx - 8.
    #    We need r8 - rdx.
    # Let's precompute neg_rdx and neg_rsi outside k-loop.

    # Reworking addressing strategy:
    # Precompute neg_j_stride = -n*8, neg_i_stride = -n^2*8.
    # Then vmovupd (%r8, %neg_rdx), %ymm4 -> r8 + (-n*8) = r8 - n*8. Correct.

    # Since we are fixing the code, I will insert the negation before the k-loop.
    # But the error is on specific lines. I will fix the whole file.

    # Let's restart the loop body with correct addressing.
    # I will output the corrected full file.

    # (The following is the corrected logic for the whole file)

    # ...
    # Inside .L_j_loop_B:
    # movq %rdx, %r9; negq %r9  # r9 = -j_stride
    # movq %rsi, %r8; negq %r8  # r8 = -i_stride? No r8 used for base.
    # Use r9 for -j_stride, r8 for -i_stride.
    # Then vmovupd (%r10,%rax,8), %ymm0 ...
    # leaq (%r10,%rax,8), %r8   # base for neighbors
    # vmovupd (%r8,%rdx), %ymm3  # j+1
    # vmovupd (%r8,%r9), %ymm4   # j-1 (r8 + (-j_stride))
    # vmovupd (%r8,%rsi), %ymm5  # i+1
    # vmovupd (%r8,%r8), %ymm6   # i-1 (r8 + (-i_stride)) -> conflict r8.
    # Use r15? No r15=tsteps. r14=n. r13=A. r12=B. rbp=n2. rbx=i. rdi=j. rsi=i_stride. rdx=j_stride. rcx=limit. rax=k. r8,r9,r10,r11 free.
    # Use r9 for -j_stride, r8 for -i_stride.
    # vmovupd (%r10,%rax,8), %ymm0
    # leaq (%r10,%rax,8), %r8
    # vmovupd (%r8,%rdx), %ymm3
    # vmovupd (%r8,%r9), %ymm4
    # vmovupd (%r8,%rsi), %ymm5
    # vmovupd (%r8,%r8), %ymm6  # r8 is -i_stride here. base is r8? No, base is the address register.
    # Addressing: base + index*scale + disp.
    # If r8 holds -i_stride, we can do vmovupd (%r10,%rax,8), %ymm0 -> center.
    # For i-1: address = center - i_stride = (%r10,%rax,8) + (-i_stride).
    # We can use base = %r10, index = %rax, scale=8, disp = -i_stride? No, disp is constant.
    # Must use register for base or index.
    # leaq (%r10,%rax,8), %r8  # r8 = center_addr
    # vmovupd (%r8,%rsi), %ymm5 # i+1
    # vmovupd (%r8,%r8), %ymm6  # r8 (base) + r8 (index)? No.
    # Need another register for -i_stride. Use r9 for -j_stride, r8 for -i_stride.
    # leaq (%r10,%rax,8), %r11  # r11 = center_addr (clobbers B_row? r11 is B_row_base. Save B_row_base elsewhere or recompute).
    # r11 = &B[i][j][0]. We need it for store.
    # Use stack or another reg. r10 = A_row_base. r11 = B_row_base.
    # r8, r9, r12, r13, r14, r15, rbx, rbp, rdi, rsi, rdx, rcx, rax used.
    # Free: r8, r9. (r12, r13, r14, r15, rbx, rbp callee saved but used).
    # Actually r12, r13, r14, r15, rbx, rbp are saved/restored. We use them for vars.
    # r8, r9, r10, r11 are caller-saved, free to use.
    # r10 = A_row, r11 = B_row.
    # Use r8 for center_addr. Use r9 for -j_stride. Need reg for -i_stride.
    # Can compute -i_stride on fly? negq %rsi -> modifies rsi (i_stride). Need rsi for next iteration? No, j-loop inner. i_stride constant for i-loop.
    # But k-loop inner. rsi used for i+1 load. If we neg rsi, we lose positive stride.
    # So keep positive strides in rdx, rsi. Put negative in r8, r9.
    # r8 = -j_stride, r9 = -i_stride.
    # leaq (%r10,%rax,8), %r11  # center_addr in r11 (clobbers B_row_base).
    # Store B_row_base in stack or r10? r10 is A_row_base.
    # We can keep B_row_base in r10? No r10=A_row.
    # Swap: r10=B_row, r11=A_row? No.
    # Just spill B_row_base to stack (8 bytes) or use r12? r12=B_base.
    # r12 is B base pointer. r13 is A base pointer.
    # rbp = n^2.
    # We can recompute B_row_base from r12, rbx, rdi, r14, rbp? Expensive.
    # Better: push %r11 (B_row_base) before k-loop, pop after. Or use register r8 for center, r9 for -j_stride, r10 for A_row, r11 for B_row.
    # Use r8 for center_addr. r9 for -j_stride. Need reg for -i_stride. r12? r12=B_base. r13=A_base.
    # Use stack slot for -i_stride.
    # Or: vmovupd (%r10,%rax,8), %ymm0 (center)
    # vmovupd -8(%r10,%rax,8), %ymm1 (k-1)
    # vmovupd 8(%r10,%rax,8), %ymm2 (k+1)
    # For j+1: vmovupd (%r10,%rax,8), %ymm3; add %rdx, %r8? No.
    # Address of center = r10 + rax*8.
    # j+1 = center + rdx.
    # j-1 = center - rdx.
    # i+1 = center + rsi.
    # i-1 = center - rsi.
    # We can load center into ymm0.
    # Then for neighbors, we need to load from center +/- stride.
    # We can use vmovupd with base=center_reg, index=stride_reg, scale=1.
    # But center_reg = r10 + rax*8. We can lea center_reg into a register (say r8).
    # Then vmovupd (%r8, %rdx), %ymm3 (j+1)
    # vmovupd (%r8, %r9), %ymm4 (j-1) where r9 = -rdx.
    # vmovupd (%r8, %rsi), %ymm5 (i+1)
    # vmovupd (%r8, %r8), %ymm6 (i-1) where r8 = -rsi? Conflict.
    # So r8 = center_addr. r9 = -j_stride. Need r10 for -i_stride? r10 is A_row.
    # Okay, let's use memory for -i_stride or compute address with lea for each load?
    # lea -8(%r8, %rsi), %r9? No, lea doesn't load.
    # vmovupd -8(%r8, %rsi) is r8 + rsi - 8. We want r8 - rsi.
    # We can do: vmovupd (%r8, %rsi), %ymm5 (i+1).
    # For i-1: we can do vmovupd (%r8, %r10) if r10 = -rsi.
    # But r10 = A_row_base. We can overwrite r10 with -i_stride inside k-loop? No, need A_row_base for next j iteration.
    # So save A_row_base (r10) and B_row_base (r11) across k-loop? They are invariant in k-loop.
    # We can move r10->r12, r11->r13? r12, r13 are base pointers.
    # Let's just spill -i_stride to stack.
    # subq $8, %rsp; movq %rsi, (%rsp); negq (%rsp) ... too slow.
    # Best: Use r9 for -j_stride. Use r8 for center_addr. Use r10 for -i_stride (clobber A_row_base, reload after k-loop).
    # r10 = A_row_base. r11 = B_row_base.
    # Before k-loop: movq %r10, %r12 (save A_row). movq %r11, %r13 (save B_row).
    # movq %rdx, %r9; negq %r9  # r9 = -j_stride
    # movq %rsi, %r10; negq %r10 # r10 = -i_stride
    # Inside k-loop:
    # leaq (%r12,%rax,8), %r8   # center_addr (r12 is saved A_row)
    # vmovupd (%r8), %ymm0      # center
    # vmovupd -8(%r8), %ymm1    # k-1
    # vmovupd 8(%r8), %ymm2     # k+1
    # vmovupd (%r8, %rdx), %ymm3 # j+1
    # vmovupd (%r8, %r9), %ymm4  # j-1
    # vmovupd (%r8, %rsi), %ymm5 # i+1
    # vmovupd (%r8, %r10), %ymm6 # i-1
    # Store to B: vmovupd %ymm0, (%r13,%rax,8) (r13 saved B_row)
    # This works. r12, r13, r14, r15, rbx, rbp, rdi, rsi, rdx, rcx, rax, r8, r9, r10, r11 used.
    # r12, r13 are callee saved? No, r12, r13 are caller saved in SysV? No, RBX, RBP, R12-R15 are callee saved.
    # We pushed r12, r13, r14, r15, rbx, rbp at start.
    # So we CAN use r12, r13, r14, r15, rbx, rbp as scratch inside function.
    # But we use r15=tsteps, r14=n, r13=A_base, r12=B_base, rbp=n2, rbx=i.
    # rdi=j, rsi=i_stride, rdx=j_stride.
    # So r8, r9, r10, r11 are free caller-saved.
    # We can use r10 for -i_stride, r9 for -j_stride, r8 for center_addr, r11 for B_row_base (or keep in r11).
    # Actually r11 is free. r10 is free.
    # Let's use:
    # r10 = A_row_base (invariant in k)
    # r11 = B_row_base (invariant in k)
    # r9 = -j_stride
    # r8 = -i_stride
    # Inside k-loop:
    # leaq (%r10,%rax,8), %rcx  # center_addr in rcx (clobbers limit? rcx is limit n-4. Recompute limit or use other reg).
    # rcx is loop limit. Use r8 for center_addr? r8 is -i_stride.
    # Use stack for center_addr? No.
    # Registers: rax=k, rbx=i, rcx=limit, rdx=j_stride, rsi=i_stride, rdi=j, rbp=n2, r8=-i_stride, r9=-j_stride, r10=A_row, r11=B_row, r12=B_base, r13=A_base, r14=n, r15=tsteps.
    # Free: r8, r9, r10, r11. (r12, r13, r14, r15, rbx, rbp used).
    # Wait, r12, r13, r14, r15, rbx, rbp are callee saved, we pushed them. We can use them freely.
    # But we use them for variables. We can spill variables to stack or use r8-r11.
    # Let's use r8 for center_addr. r9 for -j_stride. r10 for -i_stride. r11 for B_row_base.
    # r10 (A_row) and r11 (B_row) needed for address calc.
    # So: r10=A_row, r11=B_row.
    # r8 = -j_stride, r9 = -i_stride.
    # center_addr in rcx? rcx is limit.
    # Use r8 for center_addr. Then -j_stride in r9, -i_stride in r10? But r10 is A_row.
    # Okay, compute -j_stride in r9, -i_stride in r8.
    # leaq (%r10,%rax,8), %r11  # center_addr in r11 (clobbers B_row).
    # Then we lose B_row. Store B_row in r10? No r10=A_row.
    # This is getting messy. Let's just use the addressing mode with disp for k+/-1, and for j/i +/- use base=center_reg, index=stride_reg.
    # We need center_reg. We have 16 registers.
    # RAX, RBX, RCX, RDX, RSI, RDI, RBP, RSP, R8-R15.
    # Used: RAX=k, RBX=i, RCX=limit, RDX=j_stride, RSI=i_stride, RDI=j, RBP=n2, R12=B_base, R13=A_base, R14=n, R15=tsteps.
    # Free: R8, R9, R10, R11.
    # Assign: R10 = A_row_base, R11 = B_row_base.
    # R8 = -j_stride, R9 = -i_stride.
    # Need center_reg. Use R8 for center_reg? But R8=-j_stride.
    # Compute center_reg = R10 + RAX*8.
    # We can do: LEA (R10,RAX,8), R8  # R8 = center_addr. (Clobbers -j_stride).
    # Then we need -j_stride and -i_stride for loads.
    # We can reload -j_stride from memory or recompute (neg rdx).
    # Recompute is fast: MOV RDX, R9; NEG R9. But inside loop.
    # Better: Keep -j_stride in R9, -i_stride in R8. Compute center in R10? R10=A_row.
    # LEA (R10,RAX,8), R10 -> destroys A_row.
    # Save A_row, B_row on stack (16 bytes) before k-loop.
    # Then use R10, R11 for center_addr and -strides.
    # Actually, just use R8 for center_addr. R9 for -j_stride. R10 for -i_stride. R11 for B_row_base.
    # Save A_row_base in R12? R12=B_base.
    # Save A_row_base on stack.
    # push %r10 (A_row)
    # push %r11 (B_row)
    # mov %rdx, %r9; neg %r9  # -j_stride
    # mov %rsi, %r10; neg %r10 # -i_stride
    # .L_k_loop:
    #   leaq (%r10,%rax,8), %r8  # Wait, r10 is now -i_stride. A_row is on stack.
    #   leaq 0(%rsp), %r11       # A_row from stack? Slow.
    #   leaq (%r11,%rax,8), %r8  # center
    #   ...
    #   vmovupd %ymm0, (%r11,%rax,8) # B_row? B_row is at 8(%rsp).
    # pop %r11; pop %r10 after loop.
    # This adds push/pop per j-iteration (n^2 times). Acceptable.
    # But we can avoid push/pop by using R12, R13 for A_row, B_row.
    # R12=B_base, R13=A_base. We can overwrite them? We need them for next i-iteration.
    # Next i-iteration: A_row = A_base + i*n^2. We recompute from R13, RBX, RBP.
    # So we CAN overwrite R12, R13 inside j-loop!
    # R12 = A_row_base, R13 = B_row_base.
    # R8 = center_addr, R9 = -j_stride, R10 = -i_stride, R11 free.
    # Perfect.
    # Before k-loop:
    #   MOV R13, R12? No.
    #   MOV R10, R12  # R12 = A_row
    #   MOV R11, R13  # R13 = B_row
    #   MOV RDX, R9; NEG R9  # R9 = -j_stride
    #   MOV RSI, R10; NEG R10 # R10 = -i_stride
    #   (R8 free for center)
    #   R11 free.
    # Inside k-loop:
    #   LEA (R12,RAX,8), R8  # center
    #   VMOVUPD (R8), YMM0
    #   VMOVUPD -8(R8), YMM1
    #   VMOVUPD 8(R8), YMM2
    #   VMOVUPD (R8,RDX), YMM3  # j+1
    #   VMOVUPD (R8,R9), YMM4   # j-1
    #   VMOVUPD (R8,RSI), YMM5  # i+1
    #   VMOVUPD (R8,R10), YMM6  # i-1
    #   ... compute ...
    #   VMOVUPD YMM0, (R13,RAX,8) # Store to B_row
    # After k-loop: R12, R13 restored? No, we overwrite them next j-iteration anyway.
    # But we need R12=B_base, R13=A_base for next i-iteration (to compute row bases).
    # So we must restore R12, R13 from saved values or recompute.
    # We have R12=B_base, R13=A_base originally.
    # We can keep B_base in R14? R14=n.
    # We pushed R12, R13 at start. They are on stack.
    # We can reload them from stack after j-loop? Or keep copies in callee-saved regs.
    # We have RBX, RBP, R14, R15 used. R12, R13 are the only free callee-saved? No, all used.
    # Okay, spill R12, R13 to stack before j-loop (or i-loop).
    # Push R12, R13 at function start? Already pushed.
    # We can access them at fixed stack offsets.
    # Stack frame:
    # 0(%rsp) = saved R15
    # 8(%rsp) = saved R14
    # 16(%rsp) = saved R13 (A_base)
    # 24(%rsp) = saved R12 (B_base)
    # 32(%rsp) = saved RBP
    # 40(%rsp) = saved RBX
    # 48(%rsp) = return addr
    # So A_base at 16(%rsp), B_base at 24(%rsp).
    # We can load them when needed.
    # But loading from stack every i-iteration is fine.
    # Let's use R12, R13 as scratch for A_row, B_row.
    # Before k-loop:
    #   MOV %r10, %r12  # A_row
    #   MOV %r11, %r13  # B_row
    #   MOV %rdx, %r9; NEG %r9
    #   MOV %rsi, %r10; NEG %r10
    #   (R8=center, R11 free)
    # After k-loop (end of j-iteration): No need to restore R12, R13 yet.
    # At end of i-iteration (before i++), we need A_base, B_base for next i.
    # We can load from stack: MOV 16(%rsp), %r13; MOV 24(%rsp), %r12.
    # Or keep them in R14, R15? R14=n, R15=tsteps.
    # We can swap: Keep A_base in R14, n in R13? No, n used in j-loop limit.
    # Let's just load from stack at top of i-loop.
    # Top of .L_i_loop_B:
    #   MOV 16(%rsp), %r13  # A_base
    #   MOV 24(%rsp), %r12  # B_base
    #   ... compute row bases into R10, R11 ...
    # This is clean.

    # I will rewrite the entire assembly with this corrected register allocation and addressing.

