    .text
    .globl atax
    .type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rdx, %rbx        # rbx = A
    movq    %rcx, %rbp        # rbp = x
    movq    %r8,  %r13        # r13 = y
    movq    %r9,  %r12        # r12 = tmp

    # Compute row byte stride = n * 8
    leaq    (%r15,%r15,8), %rax   # rax = 9*n (temporary)
    shlq    $3, %r15              # r15 = n*8 (byte stride per row)
    # We'll keep n*8 in r15; also need n itself, save it on stack
    pushq   %r15                  # stack: n*8
    movq    %r15, %r11            # r11 = n*8 (will be used later)

    # Restore n (original) in r15 for loop counters
    movq    %r11, %rax            # rax = n*8
    shrq    $3, %rax              # rax = n (original)
    movq    %rax, %r15

    # Phase 1: tmp = A * x
    xorq    %r10, %r10            # i = 0
.Lphase1_outer:
    cmpq    %r14, %r10
    jge     .Lphase1_done

    # Compute row base: A + i*n*8 = rbx + i*(n*8)
    movq    %r10, %r11            # r11 = i
    imulq   %r15, %r11            # r11 = i*n
    leaq    (%rbx,%r11,8), %rcx   # rcx = &A[i*n]

    # Initialize accumulator to 0 (scalar)
    xorpd   %xmm0, %xmm0          # xmm0 = 0.0

    # Vector loop: j = 0; j+3 < n; j += 4
    xorq    %rdi, %rdi            # j = 0
    movq    %r15, %r8             # r8 = n (temp)
    andq    $-4, %r8              # r8 = n - (n%4)
    cmpq    %r8, %rdi
    jge     .Lphase1_tail

.Lphase1_vector:
    vmovupd (%rcx,%rdi,8), %ymm1      # load 4 A[i*n+j..j+3]
    vmovupd (%rbp,%rdi,8), %ymm2      # load 4 x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # ymm0 += A*x
    addq    $4, %rdi
    cmpq    %r8, %rdi
    jl      .Lphase1_vector

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 2 doubles
    vaddpd  %xmm0, %xmm1, %xmm0       # xmm0 = low+high
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal sum
    # Now xmm0[0] = sum

    # Tail loop: handle remaining 1-3 columns
.Lphase1_tail:
    cmpq    %r15, %rdi
    jge     .Lphase1_store
.Lphase1_scalar:
    vmovsd  (%rcx,%rdi,8), %xmm1      # load A[i*n+j]
    vmulsd  (%rbp,%rdi,8), %xmm1, %xmm1 # multiply by x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Lphase1_scalar

.Lphase1_store:
    vmovsd  %xmm0, (%r12,%r10,8)      # tmp[i] = result

    incq    %r10
    jmp     .Lphase1_outer

.Lphase1_done:
    # Phase 2: y = A^T * tmp
    xorq    %rdi, %rdi                # j = 0
.Lphase2_outer:
    cmpq    %r15, %rdi
    jge     .Lphase2_done

    # Initialize accumulator for y[j] to 0
    xorpd   %xmm0, %xmm0

    xorq    %r8, %r8                  # i = 0
.Lphase2_inner:
    cmpq    %r14, %r8
    jge     .Lphase2_store

    # Compute address A[i*n + j] = A + (i*n + j)*8
    movq    %r8, %r10                 # r10 = i
    imulq   %r15, %r10                # r10 = i*n
    leaq    (%rbx,%r10,8), %rcx       # rcx = &A[i*n]
    vmovsd  (%rcx,%rdi,8), %xmm1      # load A[i*n+j] (scalar)
    vmovsd  (%r12,%r8,8), %xmm2       # load tmp[i]
    vmulsd  %xmm2, %xmm1, %xmm1       # multiply
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate

    incq    %r8
    jmp     .Lphase2_inner

.Lphase2_store:
    vmovsd  %xmm0, (%r13,%rdi,8)      # y[j] = accumulator
    incq    %rdi
    jmp     .Lphase2_outer

.Lphase2_done:
    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
