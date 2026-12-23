.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # System V calling convention: rdi, rsi, rdx, rcx are caller-saved
    # We need n throughout, and pointers that advance
    
    movq %rdi, %r8       # r8 = n
    leaq 0(%rsi), %r9    # r9 = pointer to current row of L
    leaq 0(%rdx), %r10   # r10 = x
    leaq 0(%rcx), %r11   # r11 = y
    
    # Precompute row stride in bytes: 8 * n
    movq %r8, %rax
    shlq $3, %rax
    movq %rax, %r12      # r12 = row stride (8*n bytes)
    
    # i = 0
    xorl %r13d, %r13d
    jmp outer_loop_check

outer_loop:
    # For row i = r13:
    # y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    # Valid columns: 0 to i (inclusive), total = i+1
    
    leaq 1(,%r13), %r14  # r14 = i + 1 = number of valid entries in this row
    
    # Clear 256-bit accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Vector part: process in chunks of 4 columns
    # Number of columns to process with vectors = (i+1) rounded down to multiple of 4
    movq %r14, %rax
    andq $-4, %rax       # rax = (i+1) & ~3 = number of elements in vector part
    
    # If rax == 0, skip to scalar part
    # Number of vector iterations = rax / 4
    shrq $2, %rax        # rax = rax / 4
    testq %rax, %rax
    jz   scalar_part
    
    # Set up byte offset counter
    xorq %rcx, %rcx      # rcx = byte offset, starts at 0
    
vec_loop:
    decq %rax            # rax = remaining iterations
    jz   vec_done
    
    # Load and multiply 4 elements at once
    # L row + rcx bytes, x + rcx bytes
    vmovupd 0(%r9, %rcx), %ymm1     # Load L[i][j..j+3]
    vmovupd 0(%r10, %rcx), %ymm2    # Load x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1      # Multiply
    vaddpd %ymm1, %ymm0, %ymm0      # Accumulate
    
    addq $32, %rcx       # Advance byte offset by 32 (4 doubles)
    jmp  vec_loop

vec_done:
    # rcx now holds the byte offset for where vector processing ended
    # Number of vector elements processed = rcx / 8
    # Convert byte offset to element count
    movq %rcx, %r15
    shrq $3, %r15        # r15 = number of elements processed by vector = (i+1) & ~3
    
    # Fall through to scalar_part

scalar_part:
    # Reduce ymm0 to scalar
    # ymm0 = [s0, s1, s2, s3]
    # vshufpd $0x4, %ymm0, %ymm0, %ymm1 -> ymm1 = [s2, s3, s0, s1]
    vshufpd $0x4, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # ymm0 = [s0+s2, s1+s3, s2+s0, s3+s1]
    # Use vshufpd to combine halves
    vshufpd $0x1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # ymm0[0] = total sum of vector part
    
    # Now scalar part: process columns from r15 to i (inclusive)
    # r15 = number of elements processed by vector = (i+1) & ~3
    # We need to process j from r15 to r13 (which is i)
    
    movq %r15, %rax      # rax = j = start of scalar part
    cmpq %r13, %rax
    jg   store_y          # if rax > r13, no scalar elements
    
scalar_loop:
    # j = rax
    movq %rax, %rbx
    shlq $3, %rbx         # rbx = 8 * j (byte offset)
    
    # Load L[i][j] and x[j], multiply, add to accumulator
    vmovsd (%r9, %rbx), %xmm1      # L row element
    vmulsd (%r10, %rbx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rax
    cmpq %r13, %rax
    jle  scalar_loop
    
store_y:
    # Store y[i]
    movq %r13, %rax
    shlq $3, %rax
    movsd %xmm0, (%r11, %rax)
    
    # Advance L row pointer by stride
    addq %r12, %r9
    
    incq %r13
    jmp  outer_loop_check

outer_loop_check:
    cmpq %r8, %r13
    jge  done
    
    jmp  outer_loop
    
done:
    vzeroupper
    ret
.size trmv, .-trmv
