.section .rodata
.align 8
const_1e99: .double 1e-99
const_085: .double 0.85
const_010: .double 0.10
const_100: .double 1.0
const_075: .double 0.75
const_050: .double 0.50
const_000: .double 0.0

.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    /* Arguments:
       rdi: n (number of cells)
       rsi: q (pointer to primitive state)
       rdx: flat (pointer to output)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    /* r12: n, r13: q, rdx: flat */
    mov %rdi, %r12
    mov %rsi, %r13
    
    /* Load constants into xmm registers */
    movsd const_1e99(%rip), %xmm8      /* 1e-99 */
    movsd const_085(%rip), %xmm9       /* 0.85 */
    movsd const_010(%rip), %xmm10      /* 0.10 */
    movsd const_100(%rip), %xmm11      /* 1.0 */
    movsd const_075(%rip), %xmm12      /* 0.75 */
    movsd const_050(%rip), %xmm13      /* 0.50 */
    
    xor %rbx, %rbx           /* rbx: loop counter i */
    
.loop_start:
    cmp %rbx, %r12
    jle .loop_end
    
    /* Calculate byte offsets for Q(i, v) = q[7*(i+2)+v]
       Offset for cell (i+k) is: (i+k+2)*7*8 = (i+k+2)*56
    */
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax          /* offset for i+1 */
    
    mov %rbx, %rcx
    add $1, %rcx
    imul $56, %rcx          /* offset for i-1 */
    
    mov %rbx, %r8
    add $4, %r8
    imul $56, %r8           /* offset for i+2 */
    
    mov %rbx, %r9
    imul $56, %r9           /* offset for i-2 */
    
    mov %rbx, %r10
    add $2, %r10
    imul $56, %r10          /* offset for i */
    
    /* Load pressures */
    movsd 32(%r13,%rax), %xmm0  /* Q(i+1, PRES) */
    movsd 32(%r13,%rcx), %xmm1  /* Q(i-1, PRES) */
    movsd 32(%r13,%r8), %xmm2   /* Q(i+2, PRES) */
    movsd 32(%r13,%r9), %xmm3   /* Q(i-2, PRES) */
    
    /* dp = Q(i+1, PRES) - Q(i-1, PRES) */
    subsd %xmm1, %xmm0
    
    /* dp2 = Q(i+2, PRES) - Q(i-2, PRES) */
    subsd %xmm3, %xmm2
    
    /* Compute absolute values using andpd with sign bit mask */
    movsd %xmm0, %xmm4
    movsd %xmm2, %xmm5
    
    /* dp = abs(dp): use comisd to check if negative, then negate if needed */
    xorpd %xmm6, %xmm6         /* xmm6 = 0.0 */
    comisd %xmm6, %xmm4
    jae .dp_positive
    subsd %xmm4, %xmm6
    movsd %xmm6, %xmm4
    xorpd %xmm6, %xmm6         /* reset xmm6 */
.dp_positive:
    
    /* dp2 = abs(dp2) */
    comisd %xmm6, %xmm5
    jae .dp2_positive
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6         /* reset xmm6 */
.dp2_positive:
    
    /* Determine denominator: max(abs(dp2), 1e-99) */
    maxsd %xmm8, %xmm5      /* xmm5 = max(abs(dp2), 1e-99) */
    
    /* b = dp / max(dp2, 1e-99) */
    movsd %xmm4, %xmm7
    divsd %xmm5, %xmm7
    /* b is now in xmm7 */
    
    /* z = dp / (Q(i, GAMC) * Q(i, PRES)) */
    movsd 40(%r13,%r10), %xmm1  /* Q(i, GAMC) */
    movsd 32(%r13,%r10), %xmm2  /* Q(i, PRES) */
    mulsd %xmm1, %xmm2
    movsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    /* z is now in xmm3 */
    
    /* a = (0.85 - b) / 0.10 */
    movsd %xmm9, %xmm1
    subsd %xmm7, %xmm1
    divsd %xmm10, %xmm1
    
    /* a = clamp(a, 0.0, 1.0) */
    xorpd %xmm6, %xmm6     /* xmm6 = 0.0 */
    maxsd %xmm6, %xmm1     /* a = max(a, 0.0) */
    minsd %xmm11, %xmm1    /* a = min(a, 1.0) */
    
    /* f = 1.0 */
    movsd %xmm11, %xmm2
    
    /* if (Q(i+1, VELX) < Q(i, VELX)) */
    movsd 8(%r13,%rax), %xmm4   /* Q(i+1, VELX) */
    movsd 8(%r13,%r10), %xmm5   /* Q(i, VELX) */
    comisd %xmm5, %xmm4         /* Q(i+1, VELX) vs Q(i, VELX) */
    jge .skip_fz                /* if Q(i+1, VELX) >= Q(i, VELX), skip */
    
    /* fz = (0.75 - z) / 0.50 */
    movsd %xmm12, %xmm6
    subsd %xmm3, %xmm6
    divsd %xmm13, %xmm6
    
    /* fz = min(fz, 1.0) */
    minsd %xmm11, %xmm6
    
    /* f = max(a, fz) */
    maxsd %xmm6, %xmm1     /* xmm1 now has max(a, fz) */
    movsd %xmm1, %xmm2
    
.skip_fz:
    /* flat[i] = min(f, 1.0) */
    minsd %xmm11, %xmm2
    
    movsd %xmm2, (%rdx,%rbx,8)
    
    inc %rbx
    jmp .loop_start
    
.loop_end:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
