.file   "atax.S"
.text
.globl  atax
.type   atax, @function

atax:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers (6 pushes = 48 bytes,
    # keeps 16-byte stack alignment)
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument copy to callee-saved registers
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # ------------------------------------------------------------
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = x
    movq    %r8,  %rbx          # rbx = y
    movq    %r9,  %rbp          # rbp = tmp

    # ------------------------------------------------------------
    # 1) Zero y[0..n-1]
    # ------------------------------------------------------------
    movq    %r13, %rdx          # rdx = n
    andq    $-4, %rdx           # rdx = n4 = n & ~3 (multiple of 4)
    testq   %rdx, %rdx
    jz      .Lzero_scalar       # if n4 == 0, skip vector loop

    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = 4 zeros
    movq    %rbx, %r8           # r8 = y (destination pointer)
    movq    %rbx, %r9
    addq    %rdx, %r9
    shlq    $3, %r9             # r9 = y + n4*8 (end pointer)

.Lzero_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    cmpq    %r9, %r8
    jne     .Lzero_vec

.Lzero_scalar:
    movq    %rdx, %rcx          # rcx = n4
    cmpq    %r13, %rcx
    jge     .Lzero_done         # if n4 >= n, no remainder

    vxorpd  %xmm0, %xmm0, %xmm0 # xmm0 = 0.0
.Lzero_scalar_loop:
    vmovsd  %xmm0, (%rbx,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lzero_scalar_loop

.Lzero_done:
    # ------------------------------------------------------------
    # 2) Outer loop over i = 0 .. m-1
    # ------------------------------------------------------------
    xorq    %r10, %r10          # r10 = i = 0
    movq    %r14, %r11          # r11 = row_ptr = A

.Louter_loop:
    cmpq    %r12, %r10
    jge     .Louter_done

    # --------------------------------------------------------
    # 2.1 Compute tmp[i] = dot(A[i,:], x)
    # --------------------------------------------------------
    movq    %r13, %rdx
    andq    $-4, %rdx           # rdx = n4
    leaq    (%r11,%rdx,8), %rax # rax = end pointer for vector part

    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator
    movq    %r11, %r8           # r8 = ptr_A
    movq    %r15, %r9           # r9 = ptr_x

    cmpq    %rax, %r8
    jge     .Ldot_scalar        # if n4 == 0, skip vector loop

.Ldot_vec:
    vmovupd (%r8), %ymm1        # load 4 A elements
    vmovupd (%r9), %ymm2        # load 4 x elements
    vmulpd  %ymm2, %ymm1, %ymm1 # ymm1 = A * x
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    addq    $32, %r8
    addq    $32, %r9
    cmpq    %rax, %r8
    jne     .Ldot_vec

.Ldot_scalar:
    # Horizontal reduction of ymm0 -> xmm0 (scalar sum in low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0 # low 64 bits = sum of 4 elements

    movq    %rdx, %rcx          # rcx = j = n4
    cmpq    %r13, %rcx
    jge     .Ldot_store         # no remainder

    movapd  %xmm0, %xmm4        # xmm4 = running sum

.Ldot_scalar_loop:
    vmovsd  (%r11,%rcx,8), %xmm5    # load A[i*n + j]
    vmovsd  (%r15,%rcx,8), %xmm6    # load x[j]
    vmulsd  %xmm6, %xmm5, %xmm5     # xmm5 = A * x
    vaddsd  %xmm5, %xmm4, %xmm4     # accumulate
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ldot_scalar_loop

    movapd  %xmm4, %xmm0      # move final sum to xmm0 for store

.Ldot_store:
    vmovsd  %xmm0, (%rbp,%r10,8)  # tmp[i] = dot product

    # --------------------------------------------------------
    # 2.2 Update y: y += A[i,:] * tmp[i]
    # --------------------------------------------------------
    vbroadcastsd %xmm0, %ymm3     # ymm3 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    movq    %r11, %r8           # r8 = ptr_A
    movq    %rbx, %r9           # r9 = ptr_y
    cmpq    %rax, %r8
    jge     .Lyupdate_scalar

.Lyupdate_vec:
    vmovupd (%r8), %ymm1        # load 4 A elements
    vmovupd (%r9), %ymm2        # load 4 y elements
    vmulpd  %ymm3, %ymm1, %ymm1 # ymm1 = A * tmp[i]
    vaddpd  %ymm1, %ymm2, %ymm2 # ymm2 = y + A*tmp[i]
    vmovupd %ymm2, (%r9)        # store back
    addq    $32, %r8
    addq    $32, %r9
    cmpq    %rax, %r8
    jne     .Lyupdate_vec

.Lyupdate_scalar:
    movq    %rdx, %rcx          # rcx = j = n4
    cmpq    %r13, %rcx
    jge     .Lrow_done

.Lyupdate_scalar_loop:
    vmovsd  (%r11,%rcx,8), %xmm5    # load A[i*n + j]
    vmulsd  %xmm0, %xmm5, %xmm5     # xmm5 *= tmp[i]
    vmovsd  (%rbx,%rcx,8), %xmm6    # load y[j]
    vaddsd  %xmm5, %xmm6, %xmm6     # y[j] += A*tmp[i]
    vmovsd  %xmm6, (%rbx,%rcx,8)    # store y[j]
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lyupdate_scalar_loop

.Lrow_done:
    # --------------------------------------------------------
    # Advance to next row
    # --------------------------------------------------------
    leaq    (%r11,%r13,8), %r11   # row_ptr += n*8
    incq    %r10
    jmp     .Louter_loop

.Louter_done:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   atax, .-atax
