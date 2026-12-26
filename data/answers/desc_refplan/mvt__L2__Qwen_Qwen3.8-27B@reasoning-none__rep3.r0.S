.text
.globl mvt
.type mvt, @function

mvt:
    # n in rdi, x1 in rsi, x2 in rdx, y_1 in rcx, y_2 in r8, A in r9
    mov    rax, rdi          # rax = n
    test   rax, rax
    jle    .Ldone            # n >= 1 per spec, but guard anyway
    and    rax, -4
    mov    r10, rax          # r10 = row index i (will use rdi as i)
    
    # We'll use rdi as the row counter i
    xor    r11, r11          # r11 = i = 0
.Lrow_loop:
    # i is in r11
    mov    r12, r9           # r12 = pointer to current row of A
    mov    r13, rax          # r13 = n & -4 (vector length in elements)
    # x1[i] += sum(A[i][j] * y_1[j])
    # x2[j] += A[i][j] * y_2[i] for all j
    
    # Initialize dot product accumulator
    vpxor  ymm0, ymm0, ymm0
    
    # Broadcast y_2[i]
    vmovsd ymm1, QWORD PTR [r8 + r11*8]
    vbroadcastsd ymm1, ymm1
    
    # Vector part: j from 0 to n&-4, step 4
    xor    r14, r14          # r14 = j
    cmp    r14, r13
    jae    .Lscalar_part
    
.Lvec_loop:
    # Load A[i][j..j+3]
    vmovupd ymm2, XMMWORD PTR [r12 + r14*8]
    
    # Load y_1[j..j+3]
    vmovupd ymm3, XMMWORD PTR [rcx + r14*8]
    
    # ymm4 = A * y_1
    vmulpd ymm4, ymm2, ymm3
    
    # Accumulate into ymm0
    vaddpd ymm0, ymm0, ymm4
    
    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    # ymm5 = A * y_2[i]
    vmulpd ymm5, ymm2, ymm1
    
    # Load x2[j..j+3]
    vmovupd ymm6, XMMWORD PTR [rdx + r14*8]
    vaddpd ymm6, ymm6, ymm5
    vmovupd XMMWORD PTR [rdx + r14*8], ymm6
    
    add    r14, 4
    cmp    r14, r13
    jb     .Lvec_loop
    
.Lscalar_part:
    # Handle remaining columns j from (n & -4) to n-1
    # If n is a multiple of 4, r14 = r13 = n, so skip
    cmp    r14, rdi
    jae    .Lreduce
    
.Lscalar_loop:
    # Load A[i][j]
    vmovsd ymm2, QWORD PTR [r12 + r14*8]
    
    # Load y_1[j]
    vmovsd ymm3, QWORD PTR [rcx + r14*8]
    
    # Multiply and add to dot product
    vmulpd ymm4, ymm2, ymm3
    vaddpd ymm0, ymm0, ymm4
    
    # x2[j] += A[i][j] * y_2[i]
    # ymm5 = A[i][j] * y_2[i]
    vmulpd ymm5, ymm2, ymm1
    vmovsd ymm6, QWORD PTR [rdx + r14*8]
    vaddpd ymm6, ymm6, ymm5
    vmovsd QWORD PTR [rdx + r14*8], ymm6
    
    add    r14, 1
    cmp    r14, rdi
    jb     .Lscalar_loop
    
.Lreduce:
    # Reduce ymm0 (4 doubles) to a single double
    # Move high 128 bits to ymm1, add
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    
    # Now add to x1[i]
    vmovsd xmm2, QWORD PTR [rsi + r11*8]
    vaddsd xmm2, xmm2, xmm0
    vmovsd QWORD PTR [rsi + r11*8], xmm2
    
    # Advance to next row
    add    r11, 1
    cmp    r11, rdi
    jb     .Lrow_loop
    
.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt
