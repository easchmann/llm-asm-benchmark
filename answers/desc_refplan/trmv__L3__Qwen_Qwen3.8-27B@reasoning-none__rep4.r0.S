.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Save rsi, rdi across the outer loop
    # r12 = n (save it since rdi will be modified)
    # r13 = L pointer (will advance)
    # r14 = x
    # r15 = y
    
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = L
    movq %rdx, %r14      # r14 = x
    movq %rcx, %r15      # r15 = y
    
    # Outer loop: i from 0 to n-1
    xorl %r8d, %r8d      # r8 = i = 0
    
outer_loop:
    cmpq %r12, %r8
    jge  done
    
    # For row i, we need to compute:
    # y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    # 
    # Vector part: process j in chunks of 4 while j+3 <= i
    # Scalar part: remaining j's (at most 3)
    
    # r9 = number of valid columns in this row = i + 1
    leaq 1(,%r8), %r9    # r9 = i + 1
    
    # Clear accumulator
    vzeroaps %ymm0
    
    # Vector part: process full groups of 4 columns
    # Number of full groups = (i+1) / 4 = r9 / 4
    # We need to process j from 0 while j+3 < r9, i.e., j < r9 - 3
    
    # r11 = number of elements in vector part = (r9 & -4) rounded down to multiple of 4
    # But we need to be careful: we process while j < i, so we can process up to 4 at a time
    # The vector part processes columns 0,1,2,3 then 4,5,6,7 etc., as long as all 4 are valid
    # So the number of vector iterations is (i+1) / 4 if (i+1) >= 4, but we need the last 4 to all be <= i
    # Actually: we can do vector loads for j, j+1, j+2, j+3 where j+3 <= i
    # So the maximum j_start for vector is i - 3 (if i >= 3)
    # Number of 4-element groups = floor((i+1)/4) but we need each group's last element <= i
    # Group k covers columns 4k, 4k+1, 4k+2, 4k+3. Need 4k+3 <= i, so k <= (i-3)/4
    # Number of such k = floor((i-3)/4) + 1 if i >= 3, else 0
    # This equals floor((i+1)/4) when i+1 is not a multiple of 4, and (i+1)/4 when it is... let me think again
    # Actually simpler: vector_count = (i+1) & 0xFFFFFFFC (round down to multiple of 4)
    # But wait, if i+1 = 4, we can do one vector iteration (columns 0,1,2,3, and 3 <= i=3). Good.
    # If i+1 = 5, vector_count = 4, so we do columns 0-3, then scalar for column 4. Good.
    # If i+1 = 3, vector_count = 0, all scalar. Good.
    
    movq %r9, %r11
    andq $-4, %r11       # r11 = (i+1) rounded down to multiple of 4
    
    # Now r11/4 is the number of vector iterations
    # Each iteration processes 4 doubles at offset 8*4*j from L row and x
    
    movq %r11, %r10
    shrq $2, %r10        # r10 = r11 / 4 = number of vector iterations
    
    # Pointers for vector loading
    # L row starts at r13
    # x starts at r14
    
    # Vector loop
    movl %r10d, %r9d     # r9 = loop counter for vector iterations
    jz  scalar_part      # if r10 == 0, skip vector part
    
vec_loop:
    # j = 4 * r9 (original counter), but we're using r9 as the iteration count
    # Offset into L row = 8 * 4 * r9 = 32 * r9
    # Offset into x = 32 * r9
    
    movq %r9, %rax
    shlq $5, %rax        # rax = 32 * r9
    
    # Load 4 doubles from L row at r13 + rax
    vmovupd (%r13, %rax), %ymm1
    # Load 4 doubles from x at r14 + rax
    vmulupd (%r14, %rax), %ymm1
    # Accumulate
    vaddpd %ymm1, %ymm0, %ymm0
    
    decq %r9
    jnz  vec_loop
    
scalar_part:
    # Now reduce ymm0 to a scalar sum
    # ymm0 has 4 partial sums; we need to sum them
    # Use shufpd + addpd to reduce
    
    # ymm0 = [s0, s1, s2, s3]
    # Shuffle to get [s2, s3, s0, s1]
    vshufpd $0x1, %ymm0, %ymm0, %ymm1   # ymm1 = [s1, s0, s3, s2]? No...
    # vshufpd with imm8=0x1: dest[0]=src[1], dest[1]=src[0], dest[2]=src[3], dest[3]=src[2]
    # So ymm1 = [s1, s0, s3, s2]
    # ymm0 + ymm1 = [s0+s1, s1+s0, s2+s3, s3+s2]
    vaddpd %ymm1, %ymm0, %ymm0
    # Now ymm0[0] = s0+s1, ymm0[2] = s2+s3
    # Shuffle to add those two
    vshufpd $0x4, %ymm0, %ymm0, %ymm1   # imm8=0x4: dest[0]=src[0], dest[1]=src[2], dest[2]=src[0], dest[3]=src[2]
    # ymm1 = [s0+s1, s2+s3, s0+s1, s2+s3]
    vaddpd %ymm1, %ymm0, %ymm0
    # ymm0[0] = s0+s1+s2+s3
    
    # Extract scalar from ymm0
    vmovsd %xmm0, %xmm0    # just use low 64 bits
    
    # Now do scalar part: columns from r11 to i (inclusive)
    # These are at most 3 columns
    # r11 = start of scalar part, r9_orig = i+1 (total valid columns)
    
    movq %r11, %r10        # r10 = j = r11 (next column to process)
    
    # We need to go from j = r11 to j = i (which is r9_orig - 1)
    # But r9 was overwritten. Let me recompute: i = r8, so valid columns are 0..r8
    # Scalar part: j from r11 to r8
    
scalar_loop:
    cmpq %r8, %r10
    jg  store_y            # if r10 > r8, done with scalar part
    
    # Load L[i*n + j] and x[j]
    # L row offset for column j = 8 * j
    movq %r10, %rax
    shlq $3, %rax          # rax = 8 * j
    
    # L[i*n + j] = *(r13 + rax)
    # x[j] = *(r14 + rax)
    vmulsd (%r14, %rax), %xmm1
    vmulsd (%r13, %rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %r10
    jmp  scalar_loop
    
store_y:
    # Store y[i] = xmm0
    # y[i] is at r15 + 8*i
    movq %r8, %rax
    shlq $3, %rax
    movsd %xmm0, (%r15, %rax)
    
    # Advance L row pointer by 8*n
    leaq 8*(%r12,%r12,7), %rax   # 8*n
    addq %rax, %r13
    
    # Next row
    incq %r8
    jmp  outer_loop
    
done:
    vzeroupper
    ret
.size trmv, .-trmv
