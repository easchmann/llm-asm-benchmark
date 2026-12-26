    .text
    .globl jacobi1d
    .type jacobi1d, @function

#define BROADCAST3 .L3const

    .section .rodata
    .align 32
.L3const:
    .double 3.0, 3.0, 3.0, 3.0

    .text

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to total half-steps: 2 * tsteps
    shl $1, %rdi               # rdi = 2 * tsteps

    # Load 3.0 broadcast into ymm2
    vbroadcastsd BROADCAST3(%rip), %ymm2

    # Compute vector end = 1 + ((n - 2) & -4)
    lea -2(%rsi), %rax          # n - 2
    and $-4, %eax                # round down to multiple of 4
    lea 1(%rax), %r8             # r8 = 1 + (n-2) & ~3

    # r9 = n - 1
    lea -1(%rsi), %r9

.Lhalfstep:
    test %rdi, %rdi
    jz .Ldone

    # Vector loop: i = rax, start at 1
    mov $1, %rax
    cmp %r8, %rax
    jge .Lscalar

.Lvector:
    # Load three consecutive segments from source
    # For i, addresses: src + 8*(i-1), src + 8*i, src + 8*(i+1)
    lea -8(%rdx,%rax,8), %r10   # src + 8*i - 8
    vmovupd (%r10), %ymm0       # A[i-1..i+2]
    lea (%rdx,%rax,8), %r11     # src + 8*i
    vmovupd (%r11), %ymm1       # A[i..i+3]
    vmovupd 8(%r11), %ymm3      # A[i+1..i+4]

    # Add together and divide
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm3, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst
    vmovupd %ymm0, (%r11)       # dst[i..i+3]

    add $4, %rax
    cmp %r8, %rax
    jl .Lvector

.Lscalar:
    cmp %r9, %rax
    jge .Lscalar_done

.Lscalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movsd -8(%rdx,%rax,8), %xmm0
    addsd (%rdx,%rax,8), %xmm0
    addsd 8(%rdx,%rax,8), %xmm0
    vmovsd BROADCAST3(%rip), %xmm1  # reload 3.0 for this iteration
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    inc %rax
    cmp %r9, %rax
    jl .Lscalar_loop

.Lscalar_done:
    # Swap source and destination
    xchg %rdx, %rcx
    dec %rdi
    jmp .Lhalfstep

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
