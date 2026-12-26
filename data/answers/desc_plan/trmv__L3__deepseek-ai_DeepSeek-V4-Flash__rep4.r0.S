    .text
    .globl trmv
trmv:
    // rdi = n, rsi = L, rdx = x, rcx = y
    testq %rdi, %rdi
    jle .Ldone              // if n <= 0 (shouldn't happen) return

    xorq %r8, %r8          // i = 0

.Louter_loop:
    // Compute row pointer r10 = L + i*n*8
    movq %r8, %rax
    imulq %rdi, %rax       // rax = i * n
    leaq (%rsi, %rax, 8), %r10  // r10 = L + (i*n)*8

    // count = i+1
    leaq 1(%r8), %r9       // r9 = i + 1

    // If count < 4, skip vector loop
    cmpq $4, %r9
    jb .Lscalar_tail

    // Number of 4-element chunks
    movq %r9, %rax
    andq $-4, %rax
    shrq $2, %rax          // rax = count / 4

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r11, %r11        // offset (in doubles) = 0

.Lvector_loop:
    vmovupd (%r10, %r11, 8), %ymm1
    vmovupd (%rdx, %r11, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $4, %r11
    decq %rax
    jnz .Lvector_loop

    // Horizontal sum ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    jmp .Ltail_check

.Lscalar_tail:
    xorpd %xmm0, %xmm0
    xorq %r11, %r11

.Ltail_check:
    // r11 = already processed elements
    // r9  = total count
    cmpq %r9, %r11
    jge .Lstore_result

.Ltail_loop:
    movsd (%r10, %r11, 8), %xmm1
    movsd (%rdx, %r11, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r11
    cmpq %r9, %r11
    jl .Ltail_loop

.Lstore_result:
    // Store y[i] = xmm0 at rcx + i*8
    movq %r8, %rax
    imulq $8, %rax
    movsd %xmm0, (%rcx, %rax, 1)

    incq %r8
    cmpq %rdi, %r8
    jl .Louter_loop

.Ldone:
    vzeroupper
    ret
