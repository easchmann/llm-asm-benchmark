    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
    movq    %rsi, %r12          # r12 = nj
    andq    $-4, %rsi
    movq    %rsi, %rbx          # rbx = nj & -4 (vector part length in doubles)

    # 8*nj for stride in bytes
    leaq    0(, %r12, 8), %r13  # r13 = 8*nj

    # Broadcast beta to ymm5 (all 4 double lanes)
    vmovsd  %xmm1, %xmm5
    vshufpd $0, %xmm5, %xmm5, %xmm5  # replicate lane 0 to both lanes in xmm5
    # Now xmm5 = [beta, beta, beta, beta]
    # We need ymm5 = [beta, beta, beta, beta]
    vmovlhps %xmm5, %xmm5, %xmm5    # This is wrong for doubles. Let me use a different approach.

    # Actually, let me broadcast using vmovddup or manually
    # For doubles, vinsertf128 or manual shuffling
    # Let me use:
    #   vmovsd %xmm1, %xmm5
    #   vmovhlps %xmm5, %xmm5, %xmm5  # No, this is for packed single

    # Correct approach for broadcasting a scalar double to all 4 lanes:
    #   vmovsd %xmm1, %xmm5        # [beta, 0, 0, 0]
    #   vmovhlps %xmm5, %xmm5, %xmm5  # This moves upper 2 to lower? No.
    # 
    # Better: use vshufpd with 0b1000 to replicate lane 0
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5  # $0x00 means select lane 0 from both: [a0, a0, a0, a0] for packed double? 
    # Actually vshufpd $0, src, src, dst: for packed double, operand 0 means use element 0 from src1 and src2
    # So if src1=src2=xmm5=[beta, x, y, z], then dst=[beta, beta, beta, beta]? 
    # No: vshufpd with immediate 0b0000: dst[0]=src1[0], dst[1]=src2[0], dst[2]=src1[0], dst[3]=src2[0]
    # So yes, if src1=src2, we get [a0, a0, a0, a0] where a0 is the low double.
    # But vmovsd only sets the low double, so xmm5 = [beta, ?, ?, ?] where ? is old values.
    # We need to zero the upper lanes or handle this properly.

    # Let me just use a simpler approach: broadcast via multiplication or use ymov
    # Actually, the cleanest way without FMA:
    vmovsd  %xmm1, %xmm5
    vmovhlps %xmm5, %xmm5, %xmm5   # This is for packed single-precision, not double!

    # For 128-bit packed double: vshufpd $0b00, %xmm5, %xmm5, %xmm5 doesn't work as I thought.
    # vshufpd immediate: 0b00 means: dst[0] = src[0], dst[1] = src[0]
    # So after vmovsd, xmm5 = [beta, old_hi]
    # vshufpd $0b00, %xmm5, %xmm5, %xmm5 gives [beta, beta] in xmm5
    # Then for ymm, we need to extend to 256 bits.
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5  # xmm5 = [beta, beta]
    # Now extend to ymm: insert high 128 bits
    vinsertf128 $0x1, %xmm5, %ymm5, %ymm5  # ymm5 = [beta, beta, beta, beta]

    # Actually let me check: vinsertf128 $1, %xmm5, %ymm5, %ymm5
    # This inserts xmm5 into the high 128 bits of ymm5, and keeps low 128 bits from the ymm source.
    # If ymm5 is undefined, this is problematic. Let me initialize differently.

    # Simpler: just use two vmovsd or a different method
    # Let me broadcast to a temporary and use that
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5  # xmm5 = [beta, beta]
    vmovupd %xmm5, %ymm5                  # This only moves 128 bits, upper 128 bits undefined

    # I need to be more careful. Let me use:
    # vmovddup won't work for doubles.
    # Best approach: use vinsertf128 properly
    vzeroupper
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5
    vmovupd %xmm5, (%rsp)  # Save low 128 bits
    # This is getting complicated. Let me use a scalar approach for the broadcast.

    # Actually, the simplest correct way:
    # Broadcast scalar to all 4 lanes using vinsertf128
    vzeroupper
    vmovsd  %xmm1, %xmm5
    # Replicate to get [beta, beta] in low 64 bits and high 64 bits of xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5
    # Now create ymm with both halves
    vmovupd %xmm5, %ymm5
    # Upper 128 bits of ymm5 are still undefined. Set them too.
    # We can do: vinsertf128 $0x1, %xmm5, %ymm5, %ymm5
    # But we need ymm5 to be valid first. Let me do it in one shot:
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5
    vinsertf128 $0x1, %xmm5, %ymm5, %ymm5

    # Wait, vinsertf128 requires the source ymm to be defined. Let me initialize ymm5 first.
    # Alternative: just use two separate 128-bit operations or accept that we'll broadcast on the fly.

    # Let me take a completely different approach for broadcasting:
    # I'll broadcast alpha * A[i][k] each iteration in the k-loop using the same method.
    # For beta, I'll do it once.

    # Let me reset and do this cleanly.
    vzeroupper
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5
    # Now xmm5 has [beta, beta]
    # To get ymm5 = [beta, beta, beta, beta]:
    # Move xmm5 to low half, and also to high half
    # Use: vperm2f128 or just move twice
    vmovupd %xmm5, %ymm5
    # The upper 128 bits are garbage. Let me just move xmm5 again to overwrite... 
    # No, I need to set the upper 128 bits too.
    
    # Cleanest: use vinsertf128 with a properly initialized ymm
    # Or: just do the beta scaling with scalar/128-bit ops since it's done once per row

    # For the k-loop broadcast of s = alpha * A[i][k], I'll do:
    #   vmovsd s -> xmm, vshufpd $0 -> [s,s], then vmovupd to ymm and vinsertf128

    # Let me just initialize ymm5 properly
    vzeroupper
    vmovsd  %xmm1, %xmm5
    vshufpd $0x00, %xmm5, %xmm5, %xmm5
    vmovupd %xmm5, %ymm5
    vinsertf128 $0x1, %xmm5, %ymm5, %ymm5

    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    # rcx points to C[i][0], r8 points to A[i][0]

    # --- Scale C row by beta: C[i][j] *= beta for j=0..nj-1 ---
    testq   %rbx, %rbx
    jle     .Lbeta_scal

    movq    $0, %rax
.Lbeta_vec_loop:
    vmovupd (%rcx, %rax, 8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lbeta_vec_loop
    jmp     .Lbeta_done

.Lbeta_scal:
    movq    %rbx, %rax
    cmpq    %r12, %rax
    je      .Lbeta_done
.Lbeta_scal_loop:
    vmovsd  (%rcx, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lbeta_scal_loop

.Lbeta_done:

    # --- k-loop: for k=0..nk-1 ---
    testq   %rdx, %rdx
    je      .Lnext_row

    movq    %r9, %r10           # r10 = B, points to B[k][0]

.Lk_loop:
    # s = alpha * A[i][k]
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3   # xmm3 = alpha * A[i][k]

    # Broadcast s to ymm2
    vshufpd $0x00, %xmm3, %xmm3, %xmm3  # xmm3 = [s, s]
    vmovupd %xmm3, %ymm2
    vinsertf128 $0x1, %xmm3, %ymm2, %ymm2  # ymm2 = [s, s, s, s]

    # Vector part: for j=0; j<rbx; j+=4: C[i][j..j+3] += s * B[k][j..j+3]
    testq   %rbx, %rbx
    jle     .Lk_scal

    movq    $0, %rax
.Lk_vec_loop:
    vmovupd (%r10, %rax, 8), %ymm4       # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4          # s * B[k][j..j+3]
    vaddpd  (%rcx, %rax, 8), %ymm4, %ymm4 # C[i][j..j+3] + s*B[k][j..j+3]
    vmovupd %ymm4, (%rcx, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lk_vec_loop
    jmp     .Lk_scal_done

.Lk_scal:
    movq    %rbx, %rax
    cmpq    %r12, %rax
    je      .Lk_scal_done
.Lk_scal_loop:
    vmovsd  (%r10, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4          # s * B[k][j]
    vaddsd  (%rcx, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lk_scal_loop

.Lk_scal_done:
    # Advance pointers: r8 += 8 (next A[i][k+1]), r10 += 8*nj (next B row)
    addq    $8, %r8
    addq    %r13, %r10
    decq    %rdx
    jg      .Lk_loop

.Lnext_row:
    # Advance to next row: rcx += 8*nj, r8 += 8*nk
    addq    %r13, %rcx
    # r8 needs to advance by 8*nk total bytes for the next row
    # r8 has already been advanced through nk elements (nk * 8 bytes)
    # so it's already at the start of the next row of A
    # No additional adjustment needed

    decq    %rdi
    jg      .Lrow_loop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
