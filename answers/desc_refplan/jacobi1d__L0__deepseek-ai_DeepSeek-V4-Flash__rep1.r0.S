.text
.globl jacobi1d
.type jacobi1d, @function

.align 16
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

jaciobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq $1, %rdi                # rdi = 2 * tsteps (half-steps)
    
    # Prepare constants
    vbroadcastsd .LC0(%rip), %ymm2   # {3.0, 3.0, 3.0, 3.0}
    
    # Set up bounds
    movq %rsi, %rax              # rax = n
    subq $1, %rax                # rax = n - 1 (end of interior + 1)
    movq %rax, %r9               # r9 = n - 1 (end for scalar loop)
    subq $2, %rsi                # rsi = n - 2
    movq %rsi, %rax              # rax = n - 2
    andq $-4, %rax               # rax = (n-2) & ~3
    addq $1, %rax                # r8 = 1 + ((n-2) & -4) = vector end
    movq %rax, %r8

    # Main half-step loop
.Lhalf_step:
    testq %rdi, %rdi
    jz .Ldone
    
    # Vector part: i = 1 to r8-1 step 4
    movq $1, %rax                # i = 1
    cmpq %r8, %rax
    jge .Lscalar_loop
    
.Lvector_loop:
    # Load src[i-1..i+2] (indices i-1 to i+2)
    movq %rax, %r10
    decq %r10                    # r10 = i-1
    shlq $3, %r10                # byte offset for i-1
    leaq (%rdx, %r10), %r11      # addr = src + 8*(i-1)
    vmovupd (%r11), %ymm0        # ymm0 = src[i-1..i+2]
    
    # Load src[i..i+3]
    leaq 8(%r11), %r11           # addr = src + 8*i
    vmovupd (%r11), %ymm1        # ymm1 = src[i..i+3]
    vaddpd %ymm0, %ymm1, %ymm0   # ymm0 = src[i-1..i+2] + src[i..i+3]
    
    # Load src[i+1..i+4]
    leaq 8(%r11), %r11           # addr = src + 8*(i+1)
    vmovupd (%r11), %ymm1        # ymm1 = src[i+1..i+4]
    vaddpd %ymm0, %ymm1, %ymm0   # ymm0 = sum of three
    
    vdivpd %ymm2, %ymm0, %ymm0   # divide by 3.0
    
    # Store to dst[i..i+3]
    shlq $3, %rax                # byte offset = 8*i
    leaq (%rcx, %rax), %r11      # addr = dst + 8*i
    vmovupd %ymm0, (%r11)        # store
    
    shrq $3, %rax                # restore i
    addq $4, %rax                # i += 4
    cmpq %r8, %rax
    jl .Lvector_loop
    
.Lscalar_loop:
    cmpq %r9, %rax               # i < n-1
    jge .Lend_half_step
    
    # Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movq %rax, %r10
    decq %r10                    # i-1
    shlq $3, %r10
    leaq (%rdx, %r10), %r11      # addr src[i-1]
    movsd (%r11), %xmm0
    leaq 8(%r11), %r11           # addr src[i]
    addsd (%r11), %xmm0
    leaq 8(%r11), %r11           # addr src[i+1]
    addsd (%r11), %xmm0
    divsd %xmm2, %xmm0           # /3.0
    
    # Store
    shlq $3, %rax
    leaq (%rcx, %rax), %r11
    movsd %xmm0, (%r11)
    shrq $3, %rax
    incq %rax                    # i++
    jmp .Lscalar_loop
    
.Lend_half_step:
    # Swap pointers
    xchgq %rdx, %rcx
    decq %rdi
    jmp .Lhalf_step

.Ldone:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
