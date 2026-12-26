.text
.globl bicg
.type bicg, @function

bicg:
.cfi_startproc
    pushq   %rbx                    # save callee-saved RBX (outer loop index)
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12                    # save callee-saved R12 (row stride)
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24

    # ------------------------------------------------------------
    # Argument shuffle (System V AMD64 ABI)
    #   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p,
    #   [RSP+24] = r   (7th argument, after return addr + saved RBX + saved R12)
    # ------------------------------------------------------------
    movq    %rsi, %r10              # R10 = n (outer loop limit)
    movq    %rdx, %r11              # R11 = row_ptr = A
    movq    24(%rsp), %rdx          # RDX = r_ptr = r
    # m in RDI, s in RCX, q in R8, p in R9

    # Compute row_stride = m * 8, keep in R12
    movq    %rdi, %r12
    salq    $3, %r12                # R12 = row_stride

    # ------------------------------------------------------------
    # Zero vector s (length m)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0     # YMM0 = 0
    xorq    %rsi, %rsi              # j = 0
    jmp     .Lzero_check
.Lzero_vec:
    vmovupd %ymm0, (%rcx,%rsi,8)    # store 4 zeros
    addq    $4, %rsi
.Lzero_check:
    leaq    4(%rsi), %rax
    cmpq    %rdi, %rax
    jbe     .Lzero_vec              # while j+4 <= m

.Lzero_scalar:
    cmpq    %rdi, %rsi
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rsi,8)    # store 1 zero
    incq    %rsi
    jmp     .Lzero_scalar

.Lzero_done:
    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %rbx, %rbx              # i = 0
.Louter:
    cmpq    %r10, %rbx
    jge     .Louter_done

    # Broadcast r[i] to YMM0
    vmovsd  (%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Dot-product accumulator (vector part)
    vxorpd  %ymm1, %ymm1, %ymm1
    # Scalar remainder accumulator
    vxorpd  %xmm10, %xmm10, %xmm10

    # Inner vector loop (j = 0 .. m-1 step 4)
    xorq    %rsi, %rsi              # j = 0
    jmp     .Linner_vec_check
.Linner_vec:
    vmovupd (%r11,%rsi,8), %ymm2    # A[i][j:j+3]
    vmovupd (%r9,%rsi,8), %ymm3     # p[j:j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1 # acc += A * p

    vmovupd (%rcx,%rsi,8), %ymm4    # s[j:j+3]
    vmulpd  %ymm0, %ymm2, %ymm5     # A * r[i]
    vaddpd  %ymm5, %ymm4, %ymm4     # s += A * r[i]
    vmovupd %ymm4, (%rcx,%rsi,8)    # store updated s

    addq    $4, %rsi
.Linner_vec_check:
    leaq    4(%rsi), %rax
    cmpq    %rdi, %rax
    jbe     .Linner_vec             # while j+4 <= m

    # Inner scalar remainder loop (j = rsi .. m-1)
.Linner_scalar:
    cmpq    %rdi, %rsi
    jge     .Linner_done

    vmovsd  (%r11,%rsi,8), %xmm2
    vmovsd  (%r9,%rsi,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10   # scalar dot remainder

    vmovsd  (%rcx,%rsi,8), %xmm4
    vmulsd  %xmm0, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rsi,8)

    incq    %rsi
    jmp     .Linner_scalar

.Linner_done:
    # Horizontal sum of YMM1 -> XMM1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     # sum of 4 elements in low 64 bits

    # Add scalar remainder
    vaddsd  %xmm10, %xmm1, %xmm1

    # Store q[i]
    vmovsd  %xmm1, (%r8,%rbx,8)

    # Advance to next row
    addq    %r12, %r11              # row_ptr += row_stride
    addq    $8, %rdx                # r_ptr   += 8
    incq    %rbx                    # i++
    jmp     .Louter

.Louter_done:
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc

.size bicg, .-bicg
