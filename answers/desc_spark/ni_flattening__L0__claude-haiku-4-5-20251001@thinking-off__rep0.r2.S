# x86-64 assembly implementation of ni_flattening
# void ni_flattening(long n, const double *q, double *flat)
# Arguments (System V calling convention):
#   rdi = n (number of cells)
#   rsi = q (pointer to primitive state array)
#   rdx = flat (pointer to output array)

.globl ni_flattening
ni_flattening:
    # Stack frame setup
    pushq %rbp
    movq %rsp, %rbp
    subq $64, %rsp          # Allocate space for local variables
    
    # We'll use:
    # rdi = n
    # rsi = q
    # rdx = flat
    # rcx = i (loop counter)
    # r8-r11 for temporary calculations
    # xmm0-xmm7 for floating point operations
    
    xorq %rcx, %rcx        # i = 0
    
    # Load constants from memory locations
    movsd .LC0(%rip), %xmm4  # 1e-99
    movsd .LC1(%rip), %xmm5  # 0.85
    movsd .LC2(%rip), %xmm6  # 0.10
    movsd .LC3(%rip), %xmm7  # 1.0
    
.loop_start:
    cmp %rcx, %rdi          # if (i >= n) break
    jle .loop_end
    
    # Calculate cell indices with guard offset (G=2)
    mov %rcx, %r8
    add $2, %r8             # i+2 (guard offset for cell i)
    mov %r8, %r9
    add $1, %r9             # (i+1)+2
    mov %r8, %r10
    sub $1, %r10            # (i-1)+2
    mov %r8, %r11
    add $2, %r11            # (i+2)+2
    mov %r8, %rax
    sub $2, %rax            # (i-2)+2
    
    # Memory offset calculation: Q(i, v) = q[7*(i+2)+v] * 8
    # Each cell has 7 doubles, each double is 8 bytes, so 56 bytes per cell
    
    # Load Q(i+1, PRES) - pressure is index 4
    mov %r9, %r8
    imul $56, %r8           # 7*8*index
    add $32, %r8            # +4*8 for PRES
    movsd (%rsi,%r8), %xmm0 # Q(i+1, PRES)
    
    # Load Q(i-1, PRES)
    mov %r10, %r8
    imul $56, %r8
    add $32, %r8
    movsd (%rsi,%r8), %xmm1 # Q(i-1, PRES)
    
    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    subsd %xmm1, %xmm0
    
    # Load Q(i+2, PRES)
    mov %r11, %r8
    imul $56, %r8
    add $32, %r8
    movsd (%rsi,%r8), %xmm1 # Q(i+2, PRES)
    
    # Load Q(i-2, PRES)
    mov %rax, %r8
    imul $56, %r8
    add $32, %r8
    movsd (%rsi,%r8), %xmm2 # Q(i-2, PRES)
    
    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    subsd %xmm2, %xmm1
    
    # dp = fabs(dp)
    movsd .LC4(%rip), %xmm2  # Sign mask for fabs
    andpd %xmm2, %xmm0
    
    # dp2 = fabs(dp2)
    andpd %xmm2, %xmm1
    
    # Save dp and dp2 for later use
    movsd %xmm0, -8(%rbp)   # dp
    movsd %xmm1, -16(%rbp)  # dp2
    
    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    movsd %xmm1, %xmm3
    maxsd %xmm4, %xmm3      # max(dp2, 1e-99)
    divsd %xmm3, %xmm0      # b = dp / max(dp2, 1e-99)
    
    # Save b for later
    movsd %xmm0, -24(%rbp)
    
    # Load Q(i, GAMC) - gamma index is 5
    mov %rcx, %r8
    add $2, %r8
    imul $56, %r8
    add $40, %r8            # +5*8 for GAMC
    movsd (%rsi,%r8), %xmm0 # gamma
    
    # Load Q(i, PRES)
    mov %rcx, %r8
    add $2, %r8
    imul $56, %r8
    add $32, %r8            # +4*8 for PRES
    movsd (%rsi,%r8), %xmm1 # pressure
    
    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    movsd -8(%rbp), %xmm2   # restore dp
    mulsd %xmm0, %xmm1      # gamma * pressure
    maxsd %xmm4, %xmm1      # ensure denominator >= 1e-99
    divsd %xmm1, %xmm2      # z = dp / (gamma * pressure)
    movsd %xmm2, -32(%rbp)  # save z
    
    # a = (0.85 - b) / 0.10
    movsd -24(%rbp), %xmm0  # restore b
    movsd %xmm5, %xmm1      # 0.85
    subsd %xmm0, %xmm1      # 0.85 - b
    divsd %xmm6, %xmm1      # (0.85 - b) / 0.10
    
    # a = min(a, 1.0)
    minsd %xmm7, %xmm1
    
    # a = max(a, 0.0)
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm1      # a clamped
    movsd %xmm1, -40(%rbp)  # save a
    
    # f = 1.0
    movsd %xmm7, %xmm0      # f = 1.0
    
    # Load Q(i+1, VELX) - velocity x index is 1
    mov %r9, %r8
    imul $56, %r8
    add $8, %r8             # +1*8 for VELX
    movsd (%rsi,%r8), %xmm1 # Q(i+1, VELX)
    
    # Load Q(i, VELX)
    mov %rcx, %r8
    add $2, %r8
    imul $56, %r8
    add $8, %r8
    movsd (%rsi,%r8), %xmm2 # Q(i, VELX)
    
    # if (Q(i+1, VELX) < Q(i, VELX))
    ucomisd %xmm2, %xmm1
    jae .skip_fz_calc
    
    # fz = (0.75 - z) / 0.50
    movsd -32(%rbp), %xmm0  # restore z
    movsd .LC5(%rip), %xmm1 # 0.75
    subsd %xmm0, %xmm1      # 0.75 - z
    movsd .LC6(%rip), %xmm0 # 0.50
    divsd %xmm0, %xmm1      # fz = (0.75 - z) / 0.50
    
    # fz = min(fz, 1.0)
    minsd %xmm7, %xmm1      # fz clamped
    movsd %xmm1, %xmm2      # move fz to xmm2
    
    # f = max(a, fz)
    movsd -40(%rbp), %xmm0  # restore a
    maxsd %xmm2, %xmm0      # max(a, fz)

.skip_fz_calc:
    # flat[i] = min(f, 1.0)
    minsd %xmm7, %xmm0
    
    # Store result
    movsd %xmm0, (%rdx,%rcx,8)
    
    # Increment loop counter
    incq %rcx
    jmp .loop_start
    
.loop_end:
    # Cleanup and return
    addq $64, %rsp
    popq %rbp
    ret

# Constants section
.section .rodata
.LC0: .double 1e-99
.LC1: .double 0.85
.LC2: .double 0.10
.LC3: .double 1.0
.LC4: .double -0.0
.LC5: .double 0.75
.LC6: .double 0.50
