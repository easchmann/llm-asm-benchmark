    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # We will use:
    # rsi: pointer to current row of L (advances by 8*n per row)
    # rdx: pointer to x (base, we index into it)
    # rcx: pointer to y (base, we index into it)
    # rdi: n
    # r8: row index i
    # r9: column index j
    # r10: i+1 (number of valid entries in row i)
    # r11: r10 & ~3 (largest multiple of 4 <= i+1)
    # ymm0: accumulator for dot product
    # ymm1: temporary

    # Save callee-saved registers we might need? 
    # System V: rbx, rbp, r12-r15 are callee-saved.
    # We only use r8-r11 which are caller-saved, so no need to save.
    # But we should still follow convention if we use any. We don't.

    test rdi, rdi
    je .Lend

    # Initialize
    xor r8, r8          # i = 0
    movq $0, r9         # not really needed separately, j is per-row

.Lrow_loop:
    # r8 = i
    # Current row of L starts at rsi + 8 * n * i, but we maintain rsi as pointer to current row
    # Actually, let's keep rsi as the start of current row L[i]
    # rsi initially points to L[0]

    # Clear accumulator
    vzeroall ymm0       # or vxorps ymm0, ymm0, ymm0 but vzeroall is cleaner if AVX

    # Determine r11 = largest multiple of 4 <= i+1
    leaq (rdi), r10     # Wait, i+1 not n+1. r8 is i.
    leaq (r8, r8, 1), r10   # r10 = i + 1
    andq $-4, r10            # r10 = r10 & ~3

    # Vector part: process 4 doubles at a time from column 0 to r10-1
    # rsi points to L[i][0]
    # x base is in rdx
    # We'll use r11 as the loop counter for vector part, going down from r10 to 0 by 4
    # Or go up. Let's go up with j from 0.
    
    # Actually, simpler: j from 0, step 4, while j < r10
    movq r10, r11         # r11 = limit (multiple of 4)
    # r9 = current column offset, starts at 0
    xor r9, r9

    # rsi = pointer to L[i][0]
    # x = rdx
.Lvec_loop:
    cmpq r9, r11
    jge .Lvec_done
    # Load L[i][j..j+3] from rsi + 8*r9
    # Load x[j..j+3] from rdx + 8*r9
    vmovupd (%rsi, r9, 8), ymm1
    vmulpd (%rdx, r9, 8), ymm1, ymm1
    vaddpd ymm1, ymm0, ymm0
    addq $4, r9
    jmp .Lvec_loop
.Lvec_done:

    # Scalar part: process remaining elements from column r9 to i (inclusive)
    # r9 is now at r10, which is the next unprocessed column
    # We need to go from r9 to r8 (i), inclusive
.Lscalar_loop:
    cmpq r9, r8
    jg .Lscalar_done
    # Load L[i][r9] from rsi + 8*r9
    # Load x[r9] from rdx + 8*r9
    vmovsd (%rsi, r9, 8), xmm1
    vmulsd (%rdx, r9, 8), xmm1, xmm1
    # Add to ymm0 (lane 0)
    vaddsd xmm1, ymm0, ymm0
    addq $1, r9
    jmp .Lscalar_loop
.Lscalar_done:

    # Store result: y[i] = ymm0 (lane 0)
    # y + 8*i
    vmovsd ymm0, (%rcx, r8, 8)

    # Advance to next row
    # rsi += 8 * n
    # We need 8*n bytes. rdi = n
    leaq (rdi, rdi, 7), rax  # 8*n
    addq rax, rsi

    # Increment row index
    incq r8
    cmpq r8, rdi
    jl .Lrow_loop

.Lend:
    vzeroupper
    ret

    .size trmv, .-trmv
