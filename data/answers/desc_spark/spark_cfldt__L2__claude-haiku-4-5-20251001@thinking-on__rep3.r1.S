.globl spark_cfldt
spark_cfldt:
    # Function: double spark_cfldt(long n, const double *q, double dx, double cfl)
    # Calling convention (System V AMD64 ABI):
    #   rdi = n (number of cells)
    #   rsi = q (pointer to primitive state array)
    #   xmm0 = dx (cell spacing, positive)
    #   xmm1 = cfl (CFL number, positive)
    # Return value in xmm0
    
    # Calculate lambda = 1.0 / dx
    mov $1, %rax
    cvtsi2sd %rax, %xmm2  # Convert integer 1 to double: xmm2 = 1.0
    divsd %xmm0, %xmm2    # xmm2 = lambda = 1.0 / dx
    
    # Initialize R_star = 0.0
    xorpd %xmm4, %xmm4    # xmm4 = R_star = 0.0
    
    # Initialize loop counter
    xor %rcx, %rcx        # rcx = i (cell index)
    
.L_cell_loop:
    # Check if i < n
    cmp %rcx, %rdi
    jle .L_cell_loop_done  # Jump if i >= n
    
    # Calculate address of cell i: q + 56*i
    # (7 doubles per cell * 8 bytes per double = 56 bytes)
    mov %rcx, %rax
    imul $7, %rax            # rax = 7*i
    lea (%rsi,%rax,8), %rax  # rax = q + (7*i)*8 = q + 56*i
    
    # Load cell primitive variables
    movsd (%rax), %xmm5      # rho = q[7*i+0]
    movsd 8(%rax), %xmm6     # u = q[7*i+1]
    movsd 32(%rax), %xmm7    # p = q[7*i+4]
    movsd 40(%rax), %xmm8    # gamma = q[7*i+5]
    
    # Compute sound speed: a = sqrt(gamma * p / rho)
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9       # xmm9 = gamma * p
    divsd %xmm5, %xmm9       # xmm9 = a^2
    sqrtsd %xmm9, %xmm9      # xmm9 = a
    
    # Compute absolute value of velocity: |u|
    xorpd %xmm11, %xmm11     # xmm11 = 0.0
    comisd %xmm11, %xmm6     # Compare u with 0
    jb .L_u_negative         # Jump if u < 0
    movsd %xmm6, %xmm10      # |u| = u
    jmp .L_u_done
.L_u_negative:
    subsd %xmm6, %xmm11      # xmm11 = 0 - u = -u
    movsd %xmm11, %xmm10     # |u| = -u
.L_u_done:
    
    # Compute wave speed: s = |u| + a
    addsd %xmm9, %xmm10      # xmm10 = s
    
    # Compute normalized wave speed: R = s * lambda
    mulsd %xmm2, %xmm10      # xmm10 = R
    
    # Update R_star if R > R_star
    comisd %xmm4, %xmm10
    jbe .L_no_update         # Jump if R <= R_star
    movsd %xmm10, %xmm4      # R_star = R
    
.L_no_update:
    # Move to next cell
    inc %rcx
    jmp .L_cell_loop
    
.L_cell_loop_done:
    # Check if R_star == 0
    xorpd %xmm5, %xmm5      # xmm5 = 0.0
    comisd %xmm5, %xmm4     # Compare R_star with 0
    je .L_return_dbmax
    
    # Return cfl / R_star
    movsd %xmm1, %xmm0      # xmm0 = cfl
    divsd %xmm4, %xmm0      # xmm0 = cfl / R_star
    ret
    
.L_return_dbmax:
    # Return DBL_MAX (largest finite double)
    # DBL_MAX bit pattern: 0x7FEFFFFFFFFFFFFF
    sub $8, %rsp
    mov $0x7FEFFFFFFFFFFFFF, %rax
    mov %rax, (%rsp)
    movsd (%rsp), %xmm0
    add $8, %rsp
    ret
