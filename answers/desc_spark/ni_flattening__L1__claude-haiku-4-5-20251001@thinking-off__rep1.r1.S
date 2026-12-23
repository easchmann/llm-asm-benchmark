/* x86-64 assembly implementation of ni_flattening
 * void ni_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 */

.section .rodata
.align 8
one_e_minus_99: .double 1e-99
one_point_zero: .double 1.0
zero_point_zero: .double 0.0
zero_point_85: .double 0.85
zero_point_10: .double 0.10
zero_point_75: .double 0.75
zero_point_50: .double 0.50
abs_mask: .quad 0x7fffffffffffffff

.text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    /* r12 = n, r13 = q, r14 = flat, rbx = loop counter */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %rbx, %rbx
    
.loop_start:
    cmp %rbx, %r12
    jle .loop_end
    
    /* i = rbx */
    /* Offset for cell c: 56*(c+2) bytes from q base */
    /* Density=0, x-vel=1, y-vel=2, z-vel=3, pressure=4, gamma=5, energy=6 */
    
    /* p[i-1]: cell index i+1, offset = (i+1+2)*56 = (i+3)*56 */
    mov %rbx, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $32, %rcx           /* pressure at offset 4*8 */
    movsd (%r13, %rcx), %xmm0  /* xmm0 = p[i-1] */
    
    /* p[i+1]: cell index i+3, offset = (i+3+2)*56 = (i+5)*56 */
    mov %rbx, %rcx
    add $5, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm1  /* xmm1 = p[i+1] */
    
    /* d1 = |p[i+1] - p[i-1]| */
    subsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    andpd abs_mask(%rip), %xmm2  /* xmm2 = d1 */
    
    /* p[i-2]: cell index i, offset = (i+2)*56 */
    mov %rbx, %rcx
    add $2, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm0  /* xmm0 = p[i-2] */
    
    /* p[i+2]: cell index i+4, offset = (i+4+2)*56 = (i+6)*56 */
    mov %rbx, %rcx
    add $6, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm1  /* xmm1 = p[i+2] */
    
    /* d2 = |p[i+2] - p[i-2]| */
    subsd %xmm0, %xmm1
    movapd %xmm1, %xmm3
    andpd abs_mask(%rip), %xmm3  /* xmm3 = d2 */
    
    /* b = d1 / max(d2, 1e-99) */
    movsd one_e_minus_99(%rip), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm2, %xmm1
    divsd %xmm0, %xmm1      /* xmm1 = b */
    
    /* p[i]: cell index i+2, offset = (i+2)*56 */
    mov %rbx, %rcx
    add $2, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm0  /* xmm0 = p[i] */
    
    /* gamma[i]: cell index i+2, offset = (i+2)*56, gamma at field 5 */
    mov %rbx, %rcx
    add $2, %rcx
    imul $56, %rcx
    add $40, %rcx           /* gamma at offset 5*8 */
    movsd (%r13, %rcx), %xmm3  /* xmm3 = gamma[i] */
    
    /* z = d1 / (gamma[i] * p[i]) */
    mulsd %xmm0, %xmm3
    movsd %xmm2, %xmm0
    divsd %xmm3, %xmm0      /* xmm0 = z */
    
    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd zero_point_85(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd zero_point_10(%rip), %xmm3
    divsd %xmm3, %xmm2
    movsd one_point_zero(%rip), %xmm3
    minsd %xmm3, %xmm2
    movsd zero_point_zero(%rip), %xmm4
    maxsd %xmm4, %xmm2      /* xmm2 = a */
    
    /* f = 1 */
    movsd one_point_zero(%rip), %xmm1  /* xmm1 = f = 1.0 */
    
    /* u[i+1]: cell index i+3, offset = (i+3+2)*56 = (i+5)*56, x-vel at field 1 */
    mov %rbx, %rcx
    add $5, %rcx
    imul $56, %rcx
    add $8, %rcx            /* x-velocity at offset 1*8 */
    movsd (%r13, %rcx), %xmm4  /* xmm4 = u[i+1] */
    
    /* u[i]: cell index i+2, offset = (i+2)*56, x-vel at field 1 */
    mov %rbx, %rcx
    add $2, %rcx
    imul $56, %rcx
    add $8, %rcx
    movsd (%r13, %rcx), %xmm3  /* xmm3 = u[i] */
    
    /* if u[i+1] < u[i] */
    comisd %xmm3, %xmm4
    jge .skip_update
    
    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd zero_point_75(%rip), %xmm3
    subsd %xmm0, %xmm3
    movsd zero_point_50(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd one_point_zero(%rip), %xmm4
    minsd %xmm4, %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, %xmm1      /* xmm1 = f */
    
.skip_update:
    /* flat[i] = min(1, f) */
    movsd one_point_zero(%rip), %xmm0
    minsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %rbx, 8)
    
    inc %rbx
    jmp .loop_start
    
.loop_end:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
