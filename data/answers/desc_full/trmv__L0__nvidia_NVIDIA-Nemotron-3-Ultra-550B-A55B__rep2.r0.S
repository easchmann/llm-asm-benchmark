.section .text
.globl trmv
.type trmv, @function
.cfi_startproc
trmv:
    // Arguments:
    // RDI = n
    // RSI = L (row-major, lower triangular)
    // RDX = x
    // RCX = y

    // Register assignment:
    // R11 = n (loop limit)
    // R10 = row_base (current row pointer in L)
    // R9  = x_base
    // R8  = y_base
    // RSI = row_stride (n * 8 bytes)
    // RDI = i (row index)
    // RDX = j (column index)
    // RAX = temporary (i - 3)
    // YMM0 = vector accumulator
    // YMM1, YMM2 = vector temporaries
    // XMM3 = scalar remainder accumulator
    // XMM4, XMM5 = scalar temporaries

    mov     %rdi, %r11            // R11 = n
    mov     %rsi, %r10            // R10 = row_base = L
    mov     %rdx, %r9             // R9  = x_base
    mov     %rcx, %r8             // R8  = y_base

    // Compute row_stride = n * 8
    imul    $8, %r11, %rsi        // RSI = stride (n * 8), R11 preserved as n

    xor     %rdi, %rdi            // RDI = i = 0

.Louter_loop:
    cmp     %r11, %rdi
    jge     .Ldone                // if i >= n, exit

    // Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   // Vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3   // Scalar accumulator = 0
    xor     %rdx, %rdx            // RDX = j = 0

    // Vector loop limit: j <= i - 3
    mov     %rdi, %rax
    sub     $3, %rax              // RAX = i - 3

.Lvec_loop:
    cmp     %rax, %rdx
    jg      .Lrem_loop            // if j > i-3, go to remainder loop

    // Load 4 doubles from L[i*n + j] (row_base + j*8)
    vmovupd (%r10,%rdx,8), %ymm1
    // Load 4 doubles from x[j]
    vmovupd (%r9,%rdx,8), %ymm2
    // Multiply
    vmulpd  %ymm2, %ymm1, %ymm1
    // Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rdx              // j += 4
    jmp     .Lvec_loop

.Lrem_loop:
    cmp     %rdi, %rdx
    jg      .Lhsum                // if j > i, done with row

    // Scalar loop for remainder (j <= i)
    vmovsd  (%r10,%rdx,8), %xmm4  // Load L[i,j]
    vmovsd  (%r9,%rdx,8), %xmm5   // Load x[j]
    vmulsd  %xmm5, %xmm4, %xmm4   // Multiply
    vaddsd  %xmm4, %xmm3, %xmm3   // Accumulate scalar

    inc     %rdx                  // j++
    jmp     .Lrem_loop

.Lhsum:
    // Horizontal sum of YMM0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm4 // Extract high 128 bits
    vaddpd  %xmm4, %xmm0, %xmm0   // Add low and high halves -> [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   // Horizontal add -> [sum, sum]

    // Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0

    // Store result to y[i]
    vmovsd  %xmm0, (%r8,%rdi,8)

    // Next row
    add     %rsi, %r10            // row_base += stride
    inc     %rdi                  // i++
    jmp     .Louter_loop

.Ldone:
    vzeroupper                    // Clean upper YMM state for caller
    ret
.cfi_endproc
.size trmv, .-trmv
