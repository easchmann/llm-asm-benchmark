    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq  $1, %rdi               # rdi = 2*tsteps (half-steps)
    leaq  -2(%rsi), %rax         # n-2
    andq  $-4, %rax              # (n-2) & ~3
    leaq  1(%rax), %r8           # r8 = vector end index (1 + ((n-2)&-4))
    leaq  -1(%rsi), %r9          # r9 = n-1 (last interior index + 1)

    vbroadcastsd .LC0(%rip), %ymm2   # ymm2 = [3,3,3,3]

.Lhalf_step:
    testq %rdi, %rdi
    jz    .Ldone

    xorl  %eax, %eax             # i = 0 initially
    cmpq  %r8, %r9
    jbe   .Lscalar_only

    # Vector path possible
    cmpq  $1, %r8
    jle   .Lstart_scalar

    # Vector loop: i from 1 to r8-1 step 4
    movq  $1, %rax               # i = 1
.Lvector_loop:
    cmpq  %r8, %rax
    jge   .Lvector_done

    # Load src[i-1], src[i], src[i+1] vectors (4 doubles each)
    movq  %rdx, %r10
    leaq  -8(%r10,%rax,8), %r11  # src + (i-1)*8
    vmovupd (%r11), %ymm0        # A[i-1..i+2]

    leaq  (%r10,%rax,8), %r11    # src + i*8
    vmovupd (%r11), %ymm1        # A[i..i+3]

    vaddpd %ymm1, %ymm0, %ymm3

    leaq  8(%r10,%rax,8), %r11   # src + (i+1)*8
    vmovupd (%r11), %ymm0        # A[i+1..i+4]

    vaddpd %ymm0, %ymm3, %ymm3
    vdivpd %ymm2, %ymm3, %ymm3

    # Store to dst[i..i+3]
    leaq  (%rcx,%rax,8), %r11
    vmovupd %ymm3, (%r11)

    addq  $4, %rax
    jmp   .Lvector_loop

.Lvector_done:
    # Fall through to scalar tail
.Lstart_scalar:
    # Ensure i = r8 for scalar tail
    movq  %r8, %rax
    jmp   .Lscalar_loop

.Lscalar_only:
    # Entire interior is scalar, start at i=1
    movq  $1, %rax

.Lscalar_loop:
    cmpq  %r9, %rax
    jge   .Lswap

    movsd  -8(%rdx,%rax,8), %xmm0   # src[i-1]
    addsd  (%rdx,%rax,8), %xmm0     # + src[i]
    addsd  8(%rdx,%rax,8), %xmm0    # + src[i+1]
    divsd  %xmm2, %xmm0             # /3.0
    movsd  %xmm0, (%rcx,%rax,8)     # dst[i]
    incq  %rax
    jmp   .Lscalar_loop

.Lswap:
    xchgq %rdx, %rcx
    decq  %rdi
    jmp   .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
