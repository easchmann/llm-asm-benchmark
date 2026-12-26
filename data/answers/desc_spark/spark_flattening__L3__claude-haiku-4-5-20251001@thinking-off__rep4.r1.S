/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * rdi = n (number of cells)
 * rsi = q (primitive state, 7 doubles per cell, indexed from -3 to n+2)
 * rdx = flat (output array)
 */

.globl spark_flattening
spark_flattening:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r12        /* r12 = n */
    mov     %rsi, %r13        /* r13 = q */
    mov     %rdx, %r14        /* r14 = flat */
    
    test    %r12, %r12
    jle     .done
    
    movsd   .LC_0p85(%rip), %xmm8   /* 0.85 */
    movsd   .LC_0p75(%rip), %xmm9   /* 0.75 */
    movsd   .LC_0p25(%rip), %xmm10  /* 0.25 */
    movsd   .LC_1e_99(%rip), %xmm11 /* 1e-99 */
    movsd   .LC_1(%rip), %xmm12     /* 1.0 */
    movsd   .LC_0(%rip), %xmm13     /* 0.0 */
    movsd   .LC_0p1(%rip), %xmm14   /* 0.1 */
    movsd   .LC_0p5(%rip), %xmm15   /* 0.5 */
    
    xor     %r15, %r15        /* r15 = i (loop counter) */
.loop_i:
    cmp     %r15, %r12
    jle     .done
    
    movsd   %xmm12, %xmm0     /* min_val = 1.0 */
    
    /* Process j = i-1, i, i+1 */
    mov     $-1, %rbx         /* rbx = j offset from i */
.loop_j:
    cmp     $2, %rbx
    jge     .next_i
    
    /* Compute j */
    mov     %r15, %rax
    add     %rbx, %rax        /* j = i + rbx */
    
    /* Get velocities: vx[j+1] and vx[j-1] */
    /* vx is at offset 1 in the cell (density, vx, vy, vz, p, gamma, energy) */
    /* Cell j+1: index = (j+1+3) * 7 * 8 + 1 * 8 = (j+4)*56 + 8 */
    mov     %rax, %rcx
    add     $1, %rcx          /* j+1 */
    add     $3, %rcx          /* j+1+3 */
    imul    $56, %rcx         /* offset for cell */
    add     $8, %rcx          /* vx offset */
    movsd   (%r13,%rcx), %xmm1   /* vx[j+1] */
    
    /* Cell j-1: index = (j-1+3) * 56 + 8 */
    mov     %rax, %rcx
    sub     $1, %rcx          /* j-1 */
    add     $3, %rcx
    imul    $56, %rcx
    add     $8, %rcx
    movsd   (%r13,%rcx), %xmm2   /* vx[j-1] */
    
    /* Check if vx[j+1] < vx[j-1] */
    comisd  %xmm2, %xmm1
    jge     .not_compress     /* if vx[j+1] >= vx[j-1], value = 1.0 */
    
    /* Compression case: vx[j+1] < vx[j-1] */
    
    /* Get pressures for d = |p[j+1] - p[j-1]| */
    /* p is at offset 4: (0=rho, 1=vx, 2=vy, 3=vz, 4=p) */
    mov     %rax, %rcx
    add     $1, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    add     $32, %rcx         /* p offset = 4*8 = 32 */
    movsd   (%r13,%rcx), %xmm3   /* p[j+1] */
    
    mov     %rax, %rcx
    sub     $1, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    add     $32, %rcx
    movsd   (%r13,%rcx), %xmm4   /* p[j-1] */
    
    subsd   %xmm4, %xmm3      /* p[j+1] - p[j-1] */
    andpd   .LC_abs_mask(%rip), %xmm3   /* |p[j+1] - p[j-1]| */
    movsd   %xmm3, %xmm7      /* d = |p[j+1] - p[j-1]| */
    
    /* Get pressures for denominator: |p[j+2] - p[j-2]| */
    mov     %rax, %rcx
    add     $2, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    add     $32, %rcx
    movsd   (%r13,%rcx), %xmm3   /* p[j+2] */
    
    mov     %rax, %rcx
    sub     $2, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    add     $32, %rcx
    movsd   (%r13,%rcx), %xmm4   /* p[j-2] */
    
    subsd   %xmm4, %xmm3      /* p[j+2] - p[j-2] */
    andpd   .LC_abs_mask(%rip), %xmm3   /* |p[j+2] - p[j-2]| */
    
    /* beta = d / max(|p[j+2] - p[j-2]|, 1e-99) */
    maxsd   %xmm11, %xmm3     /* denominator = max(|p[j+2] - p[j-2]|, 1e-99) */
    movsd   %xmm7, %xmm5
    divsd   %xmm3, %xmm5      /* beta = d / denominator */
    
    /* Get gamma[j] and p[j] for z calculation */
    /* gamma is at offset 5: (0=rho, 1=vx, 2=vy, 3=vz, 4=p, 5=gamma) */
    mov     %rax, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    add     $40, %rcx         /* gamma offset = 5*8 = 40 */
    movsd   (%r13,%rcx), %xmm3   /* gamma[j] */
    
    mov     %rax, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    add     $32, %rcx
    movsd   (%r13,%rcx), %xmm4   /* p[j] */
    
    /* z = d / (gamma[j] * p[j]), but denominator at least 1e-99 */
    mulsd   %xmm4, %xmm3      /* gamma[j] * p[j] */
    maxsd   %xmm11, %xmm3     /* denominator = max(gamma*p, 1e-99) */
    movsd   %xmm7, %xmm6
    divsd   %xmm3, %xmm6      /* z = d / denominator */
    
    /* Compute (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.1, clamped to [0, 1] */
    movsd   %xmm8, %xmm2      /* 0.85 */
    subsd   %xmm5, %xmm2      /* 0.85 - beta */
    divsd   %xmm14, %xmm2     /* (0.85 - beta) / 0.1 */
    maxsd   %xmm13, %xmm2     /* clamp to >= 0 */
    minsd   %xmm12, %xmm2     /* clamp to <= 1 */
    
    /* Compute (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.5, capped at 1 */
    movsd   %xmm9, %xmm3      /* 0.75 */
    subsd   %xmm6, %xmm3      /* 0.75 - z */
    divsd   %xmm15, %xmm3     /* (0.75 - z) / 0.5 */
    maxsd   %xmm13, %xmm3     /* clamp to >= 0 */
    minsd   %xmm12, %xmm3     /* cap at 1 */
    
    /* Take maximum of the two */
    maxsd   %xmm3, %xmm2
    
    jmp     .update_min
    
.not_compress:
    movsd   %xmm12, %xmm2     /* value = 1.0 */
    
.update_min:
    minsd   %xmm2, %xmm0      /* min_val = min(min_val, value) */
    
    inc     %rbx
    jmp     .loop_j
    
.next_i:
    /* Store flat[i] = min_val */
    movsd   %xmm0, (%r14,%r15,8)
    
    inc     %r15
    jmp     .loop_i
    
.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.LC_0:       .double 0.0
.LC_1:       .double 1.0
.LC_0p1:     .double 0.1
.LC_0p25:    .double 0.25
.LC_0p5:     .double 0.5
.LC_0p75:    .double 0.75
.LC_0p85:    .double 0.85
.LC_1e_99:   .double 1e-99
.LC_abs_mask: .quad 0x7fffffffffffffff
