.text
.globl trmv
.type trmv, @function

trmv:
    # Save arguments to non-volatile working registers
    mov %rdi, %r8          # R8 = n
    mov %rsi, %r9          # R9 = L (matrix base)
    mov %rdx, %r10         # R10 = x (vector base)
    mov %rcx, %r11         # R11 = y (output base)

    xor %rax, %rax         # RAX = i = 0

outer_loop:
    cmp %r8, %rax
    jge done               # if i >= n, exit

    # ---- Row i setup ----
    # RCX = L + i * n * 8
    mov %rax, %rcx
    imul %r8, %rcx         # RCX = i * n
    shl $3, %rcx           # RCX *= 8 (byte offset)
    add %r9, %rcx          # RCX = L + i*n*8

    # RDX = x (base)
    mov %r10, %rdx

    # Vector iteration count: (i+1) / 4
    mov %rax, %rsi
    inc %rsi
    shr $2, %rsi           # RSI = (i+1) >> 2

    # Clear YMM accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # ---- Vector loop (4 doubles per iteration) ----
vector_loop:
    test %rsi, %rsi
    jz vector_done

    vmovupd (%rcx), %ymm1          # Load 4 doubles from L
    vmovupd (%rdx), %ymm2          # Load 4 doubles from x
    vmulpd %ymm1, %ymm2, %ymm3     # Multiply
    vaddpd %ymm3, %ymm0, %ymm0     # Accumulate

    add $32, %rcx                  # Advance L pointer by 4*8
    add $32, %rdx                  # Advance x pointer by 4*8
    dec %rsi
    jnz vector_loop

vector_done:
    # ---- Horizontal reduction of YMM0 to scalar in XMM0 ----
    vextractf128 $1, %ymm0, %xmm1  # High 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # Add high to low (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0    # Horizontal add -> low 64 bits = sum of 4 lanes

    # ---- Scalar cleanup for remaining (i+1) % 4 elements ----
    # RDI = x + (i+1)*8 (end pointer)
    mov %rax, %rdi
    inc %rdi
    shl $3, %rdi
    add %r10, %rdi

scalar_loop:
    cmp %rdi, %rdx
    jae scalar_done                # If x_ptr >= end, done

    vmovsd (%rcx), %xmm1           # Load L[i,j]
    vmovsd (%rdx), %xmm2           # Load x[j]
    vmulsd %xmm1, %xmm2, %xmm1     # Multiply
    vaddsd %xmm1, %xmm0, %xmm0     # Accumulate

    add $8, %rcx
    add $8, %rdx
    jmp scalar_loop

scalar_done:
    # ---- Store result ----
    vmovsd %xmm0, (%r11, %rax, 8)  # y[i] = accumulator

    # ---- Next row ----
    inc %rax
    cmp %r8, %rax
    jl outer_loop

done:
    ret

.size trmv, .-trmv
