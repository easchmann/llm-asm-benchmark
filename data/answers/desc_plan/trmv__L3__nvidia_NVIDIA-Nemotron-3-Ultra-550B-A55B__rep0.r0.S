.text
.globl trmv
.type trmv, @function

trmv:
    # ------------------------------------------------------------
    # Arguments (System V AMD64):
    #   RDI = n (long)
    #   RSI = L (const double *)
    #   RDX = x (const double *)
    #   RCX = y (double *)
    # ------------------------------------------------------------

    # Save n and compute row stride (n * 8 bytes)
    mov     %rdi, %r11              # R11 = n
    mov     %rdi, %r10
    shl     $3, %r10                # R10 = n * 8 (row stride in bytes)

    # Initialize outer loop index i = 0, row_base = L
    xor     %r8, %r8                # R8 = i = 0
    mov     %rsi, %rax              # RAX = row_base = L

.Louter_loop:
    cmp     %r11, %r8
    jge     .Ldone                  # if i >= n, exit

    # Compute vec_count = (i+1)/4 and rem_count = (i+1)%4
    mov     %r8d, %r9d
    inc     %r9d                    # R9D = i+1
    mov     %r9d, %ecx
    shr     $2, %ecx                # ECX = vec_count = (i+1) >> 2
    and     $3, %r9d                # R9D = rem_count = (i+1) & 3
    mov     %r9d, %edi              # EDI = rem_count (save for scalar loop)
    xor     %r9, %r9                # R9 = j = 0 (element index)

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized inner loop: process 4 doubles per iteration
    test    %ecx, %ecx
    jz      .Lhorizontal_reduce
.Lvec_loop:
    vmovupd (%rax,%r9,8), %ymm1     # load 4 doubles from L row
    vmovupd (%rdx,%r9,8), %ymm2     # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %r9                 # j += 4
    dec     %ecx
    jnz     .Lvec_loop

# Horizontal reduction of YMM0 (4 doubles) -> XMM0 (scalar sum)
.Lhorizontal_reduce:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> XMM1
    vaddpd  %xmm1, %xmm0, %xmm0     # add low and high halves
    vmovhlps %xmm0, %xmm0, %xmm1    # high 64 bits of XMM0 -> low 64 bits of XMM1
    vaddsd  %xmm1, %xmm0, %xmm0     # final scalar sum in XMM0

# Scalar remainder loop (rem_count = 0..3)
    test    %edi, %edi
    jz      .Lstore
.Lscalar_loop:
    vmovsd  (%rax,%r9,8), %xmm1     # load L[i][j]
    vmovsd  (%rdx,%r9,8), %xmm2     # load x[j]
    vmulsd  %xmm2, %xmm1, %xmm1     # multiply
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    inc     %r9                     # j++
    dec     %edi
    jnz     .Lscalar_loop

# Store result y[i] = sum
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

# Advance to next row
    add     %r10, %rax              # row_base += row_stride
    inc     %r8                     # i++
    jmp     .Louter_loop

.Ldone:
    ret

.size trmv, .-trmv
