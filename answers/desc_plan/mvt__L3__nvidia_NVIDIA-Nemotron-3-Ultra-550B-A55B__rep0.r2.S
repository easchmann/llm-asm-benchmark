.text
.globl mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Register assignment (System V AMD64 ABI):
    # RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
    # R10 = n (copy)
    # R11 = outer loop index i
    # R12 = stride = n * 8 (bytes)
    # R13 = row_ptr = current row of A
    # R14 = vec_limit_bytes = (n & ~3) * 8
    # RAX = inner loop byte offset j
    # YMM0 = broadcast y_2[i]
    # YMM1 = x1[i] (low 64 bits)
    # YMM2 = vector dot accumulator
    # XMM3 = scalar remainder accumulator
    # YMM4, YMM5, YMM6, YMM7 = temporaries

    movq    %rdi, %r10              # R10 = n
    movq    %r10, %r12
    shlq    $3, %r12                # R12 = stride = n * 8
    movq    %r9, %r13               # R13 = row_ptr = A
    movq    %r10, %r14
    andq    $-4, %r14               # n & ~3
    shlq    $3, %r14                # R14 = vec_limit_bytes = (n & ~3) * 8
    xorq    %r11, %r11              # R11 = i = 0

.outer_loop:
    # Broadcast y_2[i] to all lanes of YMM0
    vmovsd  (%r8,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Load x1[i] into low 64 bits of YMM1
    vmovsd  (%rsi,%r11,8), %xmm1

    # Clear accumulators
    vxorpd  %ymm2, %ymm2, %ymm2     # vector dot accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar remainder accumulator = 0

    # Inner vector loop: process 4 doubles (32 bytes) per iteration
    xorq    %rax, %rax              # byte offset j = 0
    jmp     .inner_vec_check        # enter while loop

.inner_vec_loop:
    vmovupd (%r13,%rax), %ymm4      # load A[i, j..j+3]
    vmovupd (%rcx,%rax), %ymm5      # load y_1[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm6     # YMM6 = A_chunk * y_1_chunk
    vaddpd  %ymm6, %ymm2, %ymm2     # accumulate dot product

    vmovupd (%rdx,%rax), %ymm7      # load x2[j..j+3]
    vfmadd231pd %ymm0, %ymm4, %ymm7 # YMM7 = A_chunk * y_2[i] + x2_chunk
    vmovupd %ymm7, (%rdx,%rax)      # store updated x2

    addq    $32, %rax               # j += 32 bytes (4 doubles)

.inner_vec_check:
    cmpq    %r14, %rax
    jl      .inner_vec_loop

    # Horizontal sum of YMM2 (4 partial sums) -> low 64 bits of XMM2
    vextractf128 $1, %ymm2, %xmm4   # high 128 bits -> XMM4
    vaddpd  %xmm4, %xmm2, %xmm2     # add low + high (two partial sums)
    vhaddpd %xmm2, %xmm2, %xmm2     # pairwise horizontal add -> total sum in low 64 bits

    # Remainder loop: handle last (n % 4) elements
    # RAX currently equals vec_limit_bytes (R14). Loop while RAX < R12 (n*8).
.remainder_loop:
    cmpq    %r12, %rax
    jge     .remainder_done

    vmovsd  (%r13,%rax), %xmm4      # A[i, j]
    vmovsd  (%rcx,%rax), %xmm5      # y_1[j]
    vmulsd  %xmm5, %xmm4, %xmm6     # product
    vaddsd  %xmm6, %xmm3, %xmm3     # scalar remainder accumulator

    vmovsd  (%rdx,%rax), %xmm7      # x2[j]
    vfmadd231sd %xmm0, %xmm4, %xmm7 # x2[j] = A[i,j]*y_2[i] + x2[j]
    vmovsd  %xmm7, (%rdx,%rax)      # store updated x2

    addq    $8, %rax                # j += 8 bytes
    jmp     .remainder_loop
.remainder_done:

    # Combine vector and scalar dot products, update x1[i]
    vaddsd  %xmm3, %xmm2, %xmm2     # total dot in XMM2 low
    vaddsd  %xmm2, %xmm1, %xmm1     # x1[i] += total_dot
    vmovsd  %xmm1, (%rsi,%r11,8)    # store updated x1[i]

    # Advance to next row
    addq    %r12, %r13              # row_ptr += stride
    incq    %r11                    # i++
    cmpq    %r10, %r11
    jl      .outer_loop

    # Epilogue
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size mvt, .-mvt
