.globl ni_flattening
.text

/*
 * void ni_flattening(long n, const double *q, double *flat)
 * rdi = n
 * rsi = q
 * rdx = flat
 *
 * Memory layout: q[7*(i+2)+v] where v is: 0=density, 1=vx, 2=vy, 3=vz, 4=pressure, 5=gamma, 6=internal_energy
 * 
 * For each cell i (0 to n-1):
 *   Get pressure of cells i-2, i-1, i, i+1, i+2
 *   d = |p[i+1] - p[i-1]|
 *   b = d / max(|p[i+2] - p[i-2]|, 1e-99)
 *   z = d / (gamma[i] * p[i])
 *   vx_i = velocity x of cell i
 *   vx_i1 = velocity x of cell i+1
 *   if vx_i1 < vx_i:
 *     f1 = max(0, (0.85 - b) / 0.10) clamped to [0,1]
 *     f2 = min(1, (0.75 - z) / 0.50)
 *     flat[i] = min(1, max(f1, f2))
 *   else:
 *     flat[i] = 1.0
 */

ni_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = q
    mov %rdx, %r14        # r14 = flat
    
    # Check if n < 1 (shouldn't happen per spec, but be safe)
    cmp $1, %r12
    jl .Ldone
    
    xor %r15, %r15        # r15 = i (current cell index)
    
    # Load constants
    movsd .LC_0p85(%rip), %xmm8    # 0.85
    movsd .LC_0p75(%rip), %xmm9    # 0.75
    movsd .LC_0p10(%rip), %xmm10   # 0.10
    movsd .LC_0p50(%rip), %xmm11   # 0.50
    movsd .LC_1e_99(%rip), %xmm12  # 1e-99
    movsd .LC_1p0(%rip), %xmm13    # 1.0
    movsd .LC_0p0(%rip), %xmm14    # 0.0
    
.Lloop:
    cmp %r12, %r15
    jge .Ldone
    
    # Calculate indices for cells i-2, i-1, i, i+1, i+2
    # Memory offset = 7*8 bytes per cell, index relative to cell 0 means we add 2 to index
    
    mov %r15, %rax
    add $2, %rax            # rax = i+2 (absolute index in q array)
    mov %rax, %rbx
    imul $56, %rbx          # rbx = offset for cell i (7*8=56 bytes per cell)
    
    # Load pressure of cell i
    movsd 32(%r13,%rbx), %xmm0  # offset 32 = 4*8 for pressure field
    
    # Load pressure of cell i-1 (index in array = i+1)
    mov %rax, %rcx
    sub $1, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm1
    
    # Load pressure of cell i+1 (index in array = i+3)
    mov %rax, %rcx
    add $1, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm2
    
    # Load pressure of cell i-2 (index in array = i)
    mov %rax, %rcx
    sub $2, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm3
    
    # Load pressure of cell i+2 (index in array = i+4)
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm4
    
    # d = |p[i+1] - p[i-1]|
    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5
    andpd .LC_abs_mask(%rip), %xmm5  # absolute value
    
    # denominator = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm6
    subsd %xmm3, %xmm6
    andpd .LC_abs_mask(%rip), %xmm6  # absolute value
    
    # b = d / max(denom, 1e-99)
    maxsd %xmm12, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7    # xmm7 = b
    
    # z = d / (gamma[i] * p[i])
    # Load gamma[i]
    mov %rax, %rcx
    imul $56, %rcx
    movsd 40(%r13,%rcx), %xmm15  # offset 40 = 5*8 for gamma field
    
    movsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6    # xmm6 = gamma[i] * p[i]
    movsd %xmm5, %xmm3
    divsd %xmm6, %xmm3    # xmm3 = z
    
    # Load vx[i] and vx[i+1]
    mov %rax, %rcx
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm4   # vx[i], offset 8 = 1*8
    
    mov %rax, %rcx
    add $1, %rcx
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm6   # vx[i+1]
    
    # Check if vx[i+1] < vx[i]
    ucomisd %xmm4, %xmm6
    jae .Lelse
    
    # if branch: vx[i+1] < vx[i]
    # f1 = max(0, (0.85 - b) / 0.10) clamped to [0,1]
    movsd %xmm8, %xmm4   # 0.85
    subsd %xmm7, %xmm4   # 0.85 - b
    divsd %xmm10, %xmm4  # (0.85 - b) / 0.10
    maxsd %xmm14, %xmm4  # max(0, ...)
    minsd %xmm13, %xmm4  # clamp to 1
    
    # f2 = (0.75 - z) / 0.50 capped at 1
    movsd %xmm9, %xmm5   # 0.75
    subsd %xmm3, %xmm5   # 0.75 - z
    divsd %xmm11, %xmm5  # (0.75 - z) / 0.50
    minsd %xmm13, %xmm5  # cap at 1
    
    # flat[i] = max(f1, f2), then cap at 1
    maxsd %xmm4, %xmm5
    minsd %xmm13, %xmm5
    
    mov %r15, %rcx
    movsd %xmm5, (%r14,%rcx,8)
    jmp .Lnext
    
.Lelse:
    # else: flat[i] = 1.0
    mov %r15, %rcx
    movsd %xmm13, (%r14,%rcx,8)
    
.Lnext:
    inc %r15
    jmp .Lloop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.rodata
.align 8
.LC_0p85:
    .double 0.85
.LC_0p75:
    .double 0.75
.LC_0p10:
    .double 0.10
.LC_0p50:
    .double 0.50
.LC_1e_99:
    .double 1e-99
.LC_1p0:
    .double 1.0
.LC_0p0:
    .double 0.0
.LC_abs_mask:
    .quad 0x7fffffffffffffff
